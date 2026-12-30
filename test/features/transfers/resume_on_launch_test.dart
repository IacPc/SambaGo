// QD-14: after the process is killed, an interrupted transfer must resume when
// the app next launches, not when the user happens to start another one.
//
// A real coordinator, a real queue and a real database, with the in-process
// host: the only fake is the SMB server. "Killed" is the state it leaves
// behind -- a row still marked `running`, with bytes already on disk -- and
// "launch" is a new coordinator over that database.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/credential_store.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/servers/data/server_repository.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/features/transfers/application/background_host.dart';
import 'package:samba_go/features/transfers/application/download_destination.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/application/transfer_runtime.dart';
import 'package:samba_go/features/transfers/application/transfer_sessions.dart';
import 'package:samba_go/features/transfers/application/transfers_coordinator.dart';
import 'package:samba_go/features/transfers/data/transfer_repository.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_repository.dart';

import '../../support/fake_connectivity.dart';
import '../../support/platform_stubs.dart';

const _text = TransferNotificationText(
  channelName: 'File transfers',
  channelDescription: 'Progress',
  idle: 'Nothing running',
  downloading: _downloading,
  waitingForNetwork: 'Waiting for a network',
  paused: 'Paused',
  permissionDenied: 'Notifications are hidden',
);

String _downloading(int count, int? percent) => 'Downloading $count';

class _NoCredentials implements CredentialStore {
  @override
  Future<String?> read(String profileId) async => null;
  @override
  Future<void> write(String profileId, String password) async {}
  @override
  Future<void> delete(String profileId) async {}
  @override
  Future<bool> has(String profileId) async => false;
}

class _Sessions implements TransferSessions {
  new(this._smb);
  final SmbRepository _smb;
  @override
  Future<Result<SmbRepository>> sessionFor(String s, String share) async =>
      Ok(_smb);
  @override
  Future<void> closeAll() async {}
}

/// Reports whatever a test says, and counts starts.
class _Host implements BackgroundHost {
  new(this._inner);
  final BackgroundHost _inner;
  bool alreadyRunning = false;
  int starts = 0;

  @override
  String get describe => _inner.describe;
  @override
  BackgroundHostPlacement get placement => _inner.placement;
  @override
  Future<bool> get isRunning async => alreadyRunning || await _inner.isRunning;
  @override
  Future<Result<BackgroundHostStart>> start(TransferNotificationText t) {
    starts++;
    return _inner.start(t);
  }

  @override
  Future<void> stop() => _inner.stop();
  @override
  Future<void> publishProgress(QueueSnapshot snapshot) =>
      _inner.publishProgress(snapshot);
}

void main() {
  late Directory root;
  late AppDatabase db;
  late DriftTransferRepository transfers;
  late FakeSmbRepository smb;
  late _Host host;
  late TransfersCoordinator coordinator;

  setUp(() async {
    root = Directory.systemTemp.createTempSync('resume_launch');
    db = AppDatabase.memory();
    transfers = DriftTransferRepository(database: db);
    await DriftServerRepository(
      database: db,
      credentialStore: _NoCredentials(),
    ).save(
      const ServerProfile(id: 's1', displayName: 'NAS', host: 'nas.local'),
    );
    smb = FakeSmbRepository(chunkSize: 1024);
    final queue = TransferQueue(
      repository: transfers,
      sessions: _Sessions(smb),
      partDirectory: Directory('${root.path}/parts')..createSync(),
      uploadSource: stubUploadSource(Directory('${root.path}/parts')),
      destination: () => DirectoryDestination(
        directory: Directory('${root.path}/out')..createSync(),
      ),
      connectivity: FakeConnectivity(),
    );
    host = _Host(InProcessBackgroundHost(queue: queue));
    coordinator = TransfersCoordinator(
      runtime: TransferRuntime(
        queue: queue,
        repository: transfers,
        database: null,
      ),
      host: host,
      isAndroid: false,
    );
  });

  tearDown(() async {
    await coordinator.dispose();
    await db.close();
    root.deleteSync(recursive: true);
  });

  /// A row in the state a killed process leaves it in.
  Future<TransferItem> leftBehind(TransferState state) async {
    smb.addNode(
      'film.mkv',
      FakeNode.file(bytes: Uint8List.fromList(List.filled(8192, 3))),
    );
    final item = await transfers.enqueue(
      TransferItem(
        id: transfers.newId(),
        direction: TransferDirection.download,
        serverId: 's1',
        share: 'media',
        remotePath: 'film.mkv',
        fileName: 'film.mkv',
        createdAt: DateTime.now().toUtc(),
      ),
    );
    if (state == TransferState.queued) return item;
    await transfers.transition(item.id, TransferState.running);
    if (state != TransferState.running) {
      await transfers.transition(item.id, state);
    }
    return item;
  }

  Future<TransferState?> stateOf(String id) async =>
      (await transfers.load(id))?.state;

  Future<void> settle(String id, TransferState want) async {
    for (var i = 0; i < 300; i++) {
      if (await stateOf(id) == want) return;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  test('an item the dead process left running resumes at launch', () async {
    final item = await leftBehind(TransferState.running);

    final resumed = await coordinator.resumeOnLaunch(_text);

    expect(resumed, isTrue);
    await settle(item.id, TransferState.completed);
    expect(await stateOf(item.id), TransferState.completed);
  });

  test('an item waiting for the network resumes at launch', () async {
    final item = await leftBehind(TransferState.waitingForNetwork);

    await coordinator.resumeOnLaunch(_text);

    await settle(item.id, TransferState.completed);
    expect(await stateOf(item.id), TransferState.completed);
  });

  test('an item the user paused stays paused', () async {
    final item = await leftBehind(TransferState.paused);

    final resumed = await coordinator.resumeOnLaunch(_text);

    expect(resumed, isFalse);
    expect(host.starts, 0);
    expect(await stateOf(item.id), TransferState.paused);
  });

  test('nothing to resume starts nothing', () async {
    final resumed = await coordinator.resumeOnLaunch(_text);

    expect(resumed, isFalse);
    expect(host.starts, 0);
  });

  test('a host that outlived the UI is left alone', () async {
    // The job's engine can outlive the UI's. Its `running` rows are real, and
    // marking them `queued` would have two isolates run one item.
    final item = await leftBehind(TransferState.running);
    host.alreadyRunning = true;

    final resumed = await coordinator.resumeOnLaunch(_text);

    expect(resumed, isFalse);
    expect(host.starts, 0);
    expect(await stateOf(item.id), TransferState.running);
  });

  group('Resume, Retry and "Keep both" with no host running', () {
    test('start one, so the queued row is picked up', () async {
      // The job ended or was reclaimed: the button only writes a row.
      final item = await leftBehind(TransferState.failed);
      await transfers.transition(item.id, TransferState.queued);

      final started = await coordinator.startIfWorkWaiting(_text);

      expect(started, isTrue);
      await settle(item.id, TransferState.completed);
      expect(await stateOf(item.id), TransferState.completed);
    });

    test('and leave a running host to its own queue', () async {
      final item = await leftBehind(TransferState.failed);
      await transfers.transition(item.id, TransferState.queued);
      host.alreadyRunning = true;

      expect(await coordinator.startIfWorkWaiting(_text), isFalse);
      expect(host.starts, 0);
    });
  });
}
