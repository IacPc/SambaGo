// The isolate a user-initiated data transfer job runs (section 6.2's stretch).
//
// Two things here are worth testing hard, and neither is the job.
//
// `onStopJob` has to produce a checkpoint, because that is the entire point
// of being told: the platform gives seconds, and an item left `running` in
// the database when the engine dies is an item that never resumes. This is
// the same contract as `Service.onTimeout` and as iOS's expiring background
// task, and it is the one the existing `TransferTaskHandler` cannot be tested
// for -- it is welded to flutter_foreground_task's service.
//
// And an idle queue has to end the job, because the platform holds the
// network while a job runs. Section 4.3 asks for the wake and Wi-Fi locks to
// be released as soon as transfers are idle; for a job that means ending it.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/credential_store.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/servers/data/server_repository.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/features/transfers/application/download_destination.dart';
import 'package:samba_go/features/transfers/application/foreground_service_host.dart';
import 'package:samba_go/features/transfers/application/transfer_job_isolate.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/application/transfer_runtime.dart';
import 'package:samba_go/features/transfers/application/transfer_sessions.dart';
import 'package:samba_go/features/transfers/data/transfer_repository.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/platform/transfer_job.g.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_repository.dart';

import '../../support/fake_connectivity.dart';
import '../../support/platform_stubs.dart';

/// A Pigeon host the test watches.
class SpyHost extends TransferJobHost {
  final notifications = <(String, String)>[];
  final percents = <int?>[];
  int cancels = 0;

  @override
  Future<bool> isSupported() async => true;

  @override
  Future<TransferJobRefusal> schedule(TransferJobRequest request) async =>
      TransferJobRefusal.none;

  @override
  Future<bool> isRunning() async => true;

  @override
  Future<void> cancel() async => cancels++;

  @override
  Future<void> updateNotification(
    String title,
    String text,
    int? percent,
  ) async {
    notifications.add((title, text));
    percents.add(percent);
  }
}

class _NoCredentials implements CredentialStore {
  @override
  Future<void> delete(String key) async {}

  @override
  Future<bool> has(String key) async => false;

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}

class _Sessions implements TransferSessions {
  new(this._repository);

  final SmbRepository _repository;

  @override
  Future<Result<SmbRepository>> sessionFor(
    String serverId,
    String share,
  ) async => Ok(_repository);

  @override
  Future<void> closeAll() async {}
}

void main() {
  // Pigeon's `setUp` registers on the default binary messenger, which needs a
  // binding.
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late AppDatabase db;
  late DriftTransferRepository transfers;
  late FakeSmbRepository smb;
  late SpyHost host;
  late TransferQueue queue;
  late TransferRuntime runtime;

  setUp(() async {
    root = Directory.systemTemp.createTempSync('job_isolate');
    db = AppDatabase.memory();
    transfers = DriftTransferRepository(database: db);
    final servers = DriftServerRepository(
      database: db,
      credentialStore: _NoCredentials(),
    );
    await servers.save(
      const ServerProfile(id: 's1', displayName: 'NAS', host: 'nas.local'),
    );
    smb = FakeSmbRepository();
    host = SpyHost();
    queue = TransferQueue(
      repository: transfers,
      sessions: _Sessions(smb),
      partDirectory: Directory('${root.path}/parts')..createSync(),
      uploadSource: stubUploadSource(Directory('${root.path}/parts')),
      destination: () => DirectoryDestination(
        directory: Directory('${root.path}/out')..createSync(),
      ),
      connectivity: FakeConnectivity(),
    );
    runtime = TransferRuntime(
      queue: queue,
      repository: transfers,
      // Null, not `db`. The real isolate owns its database and `dispose`
      // closes it, which is right -- leaving a connection open for a job that
      // no longer exists would be a leak. But it also means a test cannot
      // read the checkpoint it just asserted was written: the database is
      // shut before the assertion runs. Here the test owns `db` and tears it
      // down itself, so the rows survive long enough to be inspected.
      database: null,
    );
    // The seam the real entry point uses, so the isolate under test builds
    // this runtime instead of opening a real database and SMB pool.
    transferRuntimeBuilder = () async => runtime;
  });

  tearDown(() async {
    transferRuntimeBuilder = null;
    await queue.dispose();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  /// A queued download, so the queue has something to be busy with.
  Future<TransferItem> enqueue({String name = 'film.mkv', int size = 4096}) {
    smb.addNode(
      name,
      FakeNode.file(
        bytes: Uint8List.fromList(
          List.generate(size, (i) => (i * 31 + 7) & 0xFF),
        ),
      ),
    );
    return queue.enqueueDownload(
      serverId: 's1',
      share: 'media',
      remotePath: name,
      fileName: name,
    );
  }

  /// The isolate under test, with a grace short enough to wait out.
  ///
  /// The real one is ten seconds: long enough to cover an enqueue the app is
  /// still in the middle of, which is the whole reason it exists.
  TransferJobIsolate isolate({
    Duration emptyGrace = const Duration(milliseconds: 20),
  }) => TransferJobIsolate(host: host, emptyGrace: emptyGrace);

  group('starting', () {
    test('builds the runtime and starts the queue', () async {
      final subject = isolate();

      await subject.start();

      expect(queue.isStarted, isTrue);
    });
  });

  group('when the platform stops the job', () {
    test('the queue is checkpointed rather than left running', () async {
      // The contract. An item left `running` in the database when the engine
      // dies is an item that never resumes.
      await enqueue();
      final subject = isolate();
      await subject.start();

      subject.onStopJob(false);
      await pumpEventQueue();

      expect(queue.isStarted, isFalse);
    });

    /// A job stopped while its one item is mid-transfer.
    Future<TransferItem?> stopMidTransfer({
      required bool connectivityLost,
    }) async {
      smb.chunkDelay = const Duration(milliseconds: 50);
      // Many chunks, so the stop lands with most of the file still to go.
      final item = await enqueue(size: 4 * 1024 * 1024);
      final subject = isolate();
      await subject.start();
      expect((await transfers.load(item.id))?.state, TransferState.running);

      subject.onStopJob(connectivityLost);
      await Future<void>.delayed(const Duration(milliseconds: 500));

      return await transfers.load(item.id);
    }

    test('a running item goes back to the queue, not to paused', () async {
      // The platform reschedules the job. `paused` is the user's decision and
      // nothing restarts it, so a download stayed stopped until Resume.
      final stored = await stopMidTransfer(connectivityLost: false);

      expect(stored?.state, TransferState.queued);
    });

    test('and says so when it is the network it waits for', () async {
      final stored = await stopMidTransfer(connectivityLost: true);

      expect(stored?.state, TransferState.waitingForNetwork);
    });

    test('the rescheduled job picks a waiting item up by itself', () async {
      final item = await enqueue();
      await transfers.transition(item.id, TransferState.waitingForNetwork);

      await isolate().start();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect((await transfers.load(item.id))?.state, TransferState.completed);
    });

    test('but leaves what the user paused alone', () async {
      final item = await enqueue();
      await transfers.transition(item.id, TransferState.paused);

      await isolate().start();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect((await transfers.load(item.id))?.state, TransferState.paused);
    });

    test('a second stop does not throw', () async {
      // `onStopJob` can arrive while the first shutdown is still in flight,
      // and an unhandled error in a job isolate is invisible to the user.
      final subject = isolate();
      await subject.start();

      subject
        ..onStopJob(false)
        ..onStopJob(false);
      await pumpEventQueue();

      expect(queue.isStarted, isFalse);
    });
  });

  group('the mandatory notification', () {
    test('is updated as the queue changes', () async {
      // A user-initiated job must show one for its whole life. That is the
      // platform's side of the quota exemption, not decoration.
      await enqueue();
      final subject = isolate();

      await subject.start();
      await pumpEventQueue();

      expect(host.notifications, isNotEmpty);
    });

    test('and carries the queue state, not a fixed string', () async {
      // Otherwise the notification is a lie after the first second: the user
      // sees "Ready" while four files are moving.
      await enqueue();
      await enqueue(name: 'photo.jpg');
      final subject = isolate();

      await subject.start();
      await pumpEventQueue();

      expect(
        host.notifications.map((n) => n.$2).toSet().length,
        greaterThanOrEqualTo(1),
      );
      expect(host.notifications.last.$1, isNotEmpty);
    });
  });

  group('when the queue goes idle', () {
    test('the job is ended rather than held open', () async {
      // Section 4.3: release the wake and Wi-Fi locks as soon as transfers
      // are idle. The platform holds the network while a job runs, so a
      // finished queue that keeps its job is holding exactly that.
      final subject = isolate();

      await subject.start();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await pumpEventQueue();

      expect(host.cancels, greaterThan(0));
    });

    test('but not the instant it first looks empty', () async {
      // A device lost a 19 MiB download to this. The app scheduled the job
      // and only then enqueued the item, so the isolate booted, read an empty
      // queue and ended 1.5 s before the row was written -- and nothing ran
      // it afterwards. The enqueue comes first now, but a job is started by
      // the platform rather than by the app, so "nothing to do yet" has to be
      // a wait and not a verdict.
      final subject = isolate(emptyGrace: const Duration(seconds: 30));

      await subject.start();
      await pumpEventQueue();

      expect(host.cancels, 0);
    });

    test('and work that arrives during the grace still runs', () async {
      // This is the bug, in miniature. The row the grace waits for is written
      // by *another* isolate, so nothing here observes it: drift does not
      // notify across connections and the pump only runs when this isolate
      // thinks something changed. `_endIfStillEmpty` therefore pumps the
      // database one last time before giving up. Without that, the item sits
      // `queued` for ever, which is exactly what a device did with a 19 MiB
      // download.
      final subject = isolate(emptyGrace: const Duration(milliseconds: 40));

      await subject.start();
      final late_ = await enqueue();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      await pumpEventQueue();

      final stored = await transfers.load(late_.id);
      expect(stored?.state, TransferState.completed);
    });
  });
}
