// QD-15: a queued transfer that nothing ever runs, and Pause/Resume that do
// nothing.
//
// A user-initiated job's queue lives in the job's isolate; the UI commands a
// *different* `TransferQueue` over the same database (`JobTransferController`
// sends every command to the UI isolate's local queue, which is not started).
// These tests build exactly that: two real queues over one database, one
// running in a `TransferJobIsolate` and one that only writes rows. Nothing but
// the SMB server is faked.
import 'dart:async';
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
import 'package:samba_go/features/transfers/application/transfer_worker.dart';
import 'package:samba_go/features/transfers/data/transfer_repository.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/platform/transfer_job.g.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_repository.dart';

import '../../support/fake_connectivity.dart';
import '../../support/platform_stubs.dart';

class _Host extends TransferJobHost {
  @override
  Future<bool> isSupported() async => true;
  @override
  Future<TransferJobRefusal> schedule(TransferJobRequest request) async =>
      TransferJobRefusal.none;
  @override
  Future<bool> isScheduled() async => true;
  @override
  Future<void> cancel() async {}
  @override
  Future<void> updateNotification(
    String title,
    String text,
    int? percent,
  ) async {}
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
  Future<Result<SmbRepository>> sessionFor(String s, String share) async =>
      Ok(_repository);
  @override
  Future<void> closeAll() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late AppDatabase db;
  late DriftTransferRepository transfers;
  late FakeSmbRepository smb;
  late TransferQueue jobQueue; // the job isolate's queue
  late TransferQueue uiQueue; // the UI isolate's queue: never started
  late TransferJobIsolate job;

  TransferQueue buildQueue({
    TransferWorker Function(TransferQueueWorkerRequest)? workerFactory,
    Duration cancelGrace = const Duration(milliseconds: 100),
  }) => TransferQueue(
    cancelGrace: cancelGrace,
    repository: transfers,
    sessions: _Sessions(smb),
    partDirectory: Directory('${root.path}/parts')..createSync(),
    uploadSource: stubUploadSource(Directory('${root.path}/parts')),
    destination: () => DirectoryDestination(
      directory: Directory('${root.path}/out')..createSync(),
    ),
    connectivity: FakeConnectivity(),
    workerFactory: workerFactory,
  );

  setUp(() async {
    root = Directory.systemTemp.createTempSync('job_cross');
    db = AppDatabase.memory();
    transfers = DriftTransferRepository(database: db);
    await DriftServerRepository(
      database: db,
      credentialStore: _NoCredentials(),
    ).save(
      const ServerProfile(id: 's1', displayName: 'NAS', host: 'nas.local'),
    );
    smb = FakeSmbRepository(
      chunkSize: 1024,
      chunkDelay: const Duration(milliseconds: 5),
    );
    jobQueue = buildQueue();
    uiQueue = buildQueue();
    transferRuntimeBuilder = () async =>
        TransferRuntime(queue: jobQueue, repository: transfers, database: null);
  });

  tearDown(() async {
    transferRuntimeBuilder = null;
    await jobQueue.dispose();
    await uiQueue.dispose();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  Future<TransferItem> seed({
    required TransferState state,
    String name = 'film.mkv',
    int size = 4096,
  }) async {
    smb.addNode(
      name,
      FakeNode.file(bytes: Uint8List.fromList(List.filled(size, 7))),
    );
    final item = await transfers.enqueue(
      TransferItem(
        id: transfers.newId(),
        direction: TransferDirection.download,
        serverId: 's1',
        share: 'media',
        remotePath: name,
        fileName: name,
        createdAt: DateTime.now().toUtc(),
      ),
    );
    if (state != TransferState.queued) {
      await transfers.transition(item.id, TransferState.running);
      await transfers.transition(item.id, state);
    }
    return item;
  }

  Future<void> eventually(
    Future<bool> Function() test, {
    String reason = 'condition never became true',
    Duration within = const Duration(seconds: 6),
  }) async {
    final deadline = DateTime.now().add(within);
    while (DateTime.now().isBefore(deadline)) {
      if (await test()) return;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    fail(reason);
  }

  Future<TransferState?> stateOf(String id) async =>
      (await transfers.load(id))?.state;

  group('a row the UI isolate wrote while the job was already running', () {
    test('Resume on a paused item runs it', () async {
      final item = await seed(state: TransferState.paused);
      job = TransferJobIsolate(
        host: _Host(),
        emptyGrace: const Duration(minutes: 5),
        syncInterval: const Duration(milliseconds: 50),
      );
      await job.start();

      await uiQueue.resume(item.id); // what the Resume button does

      await eventually(
        () async => await stateOf(item.id) == TransferState.completed,
        reason:
            'the job never picked up a row the UI queued: Resume did nothing',
      );
    });

    test('Retry on a failed item runs it', () async {
      final item = await seed(state: TransferState.failed);
      job = TransferJobIsolate(
        host: _Host(),
        emptyGrace: const Duration(minutes: 5),
        syncInterval: const Duration(milliseconds: 50),
      );
      await job.start();

      await uiQueue.retry(item.id);

      await eventually(
        () async => await stateOf(item.id) == TransferState.completed,
        reason: 'Retry did nothing',
      );
    });

    test('Keep both on a conflicted item runs it', () async {
      // The QA path: the upload failed on a name collision, the dialog was
      // answered, and the upload "never started".
      final item = await seed(state: TransferState.failed);
      job = TransferJobIsolate(
        host: _Host(),
        emptyGrace: const Duration(minutes: 5),
        syncInterval: const Duration(milliseconds: 50),
      );
      await job.start();

      await uiQueue.resolveConflict(item.id, ConflictPolicy.keepBoth);

      await eventually(
        () async => await stateOf(item.id) == TransferState.completed,
        reason: 'the item answered with Keep both never ran',
      );
    });

    test('Pause on a running item stops its worker', () async {
      final item = await seed(
        state: TransferState.queued,
        size: 4 * 1024 * 1024,
      );
      job = TransferJobIsolate(
        host: _Host(),
        emptyGrace: const Duration(minutes: 5),
        syncInterval: const Duration(milliseconds: 50),
      );
      await job.start();
      await eventually(() async => jobQueue.runningCount == 1);

      await uiQueue.pause(item.id);

      await eventually(
        () async => jobQueue.runningCount == 0,
        reason: 'the worker kept running after the user paused it',
      );
      expect(await stateOf(item.id), TransferState.paused);
    });
  });

  group('a worker that never answers', () {
    test('Pause then Resume runs the item again', () async {
      // A connect that hangs ignores its cancel token, so the worker never
      // leaves. The queue used to keep the item in its active set for ever,
      // so Resume found "already running" and did nothing.
      var calls = 0;
      final hang = Completer<Result<TransferOutcome>>();
      final queue = buildQueue(
        workerFactory: (request) {
          calls++;
          return calls == 1
              ? _HangingWorker(hang.future)
              : const _CompletingWorker();
        },
      );
      addTearDown(queue.dispose);
      final item = await seed(state: TransferState.queued);
      await queue.start();
      await eventually(() async => calls == 1);

      await queue.pause(item.id);
      await queue.resume(item.id);

      await eventually(
        () async => await stateOf(item.id) == TransferState.completed,
        reason: 'Resume did nothing while the first worker was hung',
      );
      hang.complete(Err(SmbFailure.of(SmbFailureKind.cancelled)));
    });
  });
}

/// A worker stuck where a native connect is: it never looks at its token.
class _HangingWorker implements TransferWorker {
  const new(this._never);
  final Future<Result<TransferOutcome>> _never;
  @override
  Future<Result<TransferOutcome>> run(
    TransferItem item, {
    TransferProgressCallback? onProgress,
    CancelToken? cancel,
  }) => _never;
}

class _CompletingWorker implements TransferWorker {
  const new();
  @override
  Future<Result<TransferOutcome>> run(
    TransferItem item, {
    TransferProgressCallback? onProgress,
    CancelToken? cancel,
  }) async =>
      Ok(TransferOutcome(item: item.copyWith(state: TransferState.completed)));
}
