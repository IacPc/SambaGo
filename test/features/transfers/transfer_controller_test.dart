// The seam that hides *where* the queue runs. The local controller is checked
// against a real queue; the service controller against a fake channel,
// because the real one needs a running Android service.
import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/credential_store.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/servers/data/server_repository.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/features/transfers/application/download_destination.dart';
import 'package:samba_go/features/transfers/application/transfer_controller.dart';
import 'package:samba_go/features/transfers/application/transfer_messages.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/application/transfer_sessions.dart';
import 'package:samba_go/features/transfers/data/transfer_repository.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/smb/smb_repository.dart';

import '../../support/platform_stubs.dart';

/// A session provider that always refuses, so nothing actually transfers.
///
/// These tests are about the controller, not the bytes. [gate] lets a test
/// hold a worker inside `sessionFor`, which is how it keeps an item in
/// `running` long enough to pause: without it the refusal wins the race and
/// the item is `failed` before the command arrives.
class _NoSessions implements TransferSessions {
  Completer<void>? gate;

  @override
  Future<Result<SmbRepository>> sessionFor(
    String serverId,
    String share,
  ) async {
    await gate?.future;
    return const Err(MissingTransferServerFailure());
  }

  @override
  Future<void> closeAll() async {}
}

/// Connectivity that never changes, so the queue stops reaching for a channel
/// that only exists on a device.
class _AlwaysOnline implements Connectivity {
  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream<List<ConnectivityResult>>.empty();

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => const [
    ConnectivityResult.wifi,
  ];
}

/// A credential store nothing reads from, since nothing here connects.
class _NoCredentials implements CredentialStore {
  @override
  Future<void> write(String key, String value) async {}

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> delete(String key) async {}

  @override
  Future<bool> has(String profileId) async => false;
}

class _NowhereDestination implements DownloadDestination {
  @override
  String get describe => 'nowhere';

  @override
  Future<Result<PublishedFile>> publish({
    required File partFile,
    required String fileName,
  }) async => const Err(StorageFailure(message: 'no'));

  @override
  Future<String> uniqueName(String fileName) async => fileName;
}

void main() {
  group('LocalTransferController', () {
    late AppDatabase db;
    late DriftTransferRepository repository;
    late TransferQueue queue;
    late LocalTransferController controller;
    late Directory parts;
    late _NoSessions sessions;

    setUp(() async {
      db = AppDatabase.memory();
      repository = DriftTransferRepository(database: db);
      parts = await Directory.systemTemp.createTemp('controller_test');
      // transfer_rows.server_id is a foreign key onto server_rows with
      // ON DELETE CASCADE, so a queued item needs a server that exists.
      await DriftServerRepository(
        database: db,
        credentialStore: _NoCredentials(),
      ).save(
        const ServerProfile(id: 'p1', displayName: 'NAS', host: 'nas.local'),
      );
      sessions = _NoSessions();
      queue = TransferQueue(
        repository: repository,
        sessions: sessions,
        partDirectory: parts,
        uploadSource: stubUploadSource(parts),
        destination: _NowhereDestination.new,
        connectivity: _AlwaysOnline(),
      );
      controller = LocalTransferController(queue: queue);
    });

    tearDown(() async {
      await controller.dispose();
      await queue.dispose();
      await db.close();
      if (parts.existsSync()) await parts.delete(recursive: true);
    });

    test('a revision increases with every snapshot', () async {
      final seen = <int>[];
      final sub = controller.events.listen((e) => seen.add(e.revision));
      addTearDown(sub.cancel);

      await queue.start();
      await queue.enqueueDownload(
        serverId: 'p1',
        share: 'media',
        remotePath: 'a.mkv',
        fileName: 'a.mkv',
      );
      await pumpEventQueue();

      expect(seen, isNotEmpty);
      // Strictly increasing, because the UI uses it to decide whether an
      // event is newer than the one it already drew.
      expect(seen, orderedEquals(List.generate(seen.length, (i) => i + 1)));
    });

    test('latest lets a screen open without waiting for a change', () async {
      await queue.start();
      await queue.enqueueDownload(
        serverId: 'p1',
        share: 'media',
        remotePath: 'a.mkv',
        fileName: 'a.mkv',
      );
      await pumpEventQueue();

      expect(controller.latest, isNotNull);
      expect(controller.latest!.revision, greaterThan(0));
    });

    test('a command reaches the queue', () async {
      // Held inside `sessionFor`, so the item is genuinely running when the
      // pause arrives -- which is the case the command path has to handle.
      sessions.gate = Completer<void>();
      await queue.start();
      await controller.enqueueDownload(
        serverId: 'p1',
        share: 'media',
        remotePath: 'a.mkv',
        fileName: 'a.mkv',
      );
      await pumpEventQueue();

      final items = await repository.loadAll();
      expect(items, hasLength(1));
      expect(items.single.state, TransferState.running);

      await controller.pause(items.single.id);
      expect(
        (await repository.load(items.single.id))!.state,
        TransferState.paused,
      );

      await controller.resume(items.single.id);
      expect(
        (await repository.load(items.single.id))!.state,
        isNot(TransferState.paused),
      );

      sessions.gate!.complete();
      await pumpEventQueue();
    });

    test('refresh re-publishes under a new revision', () async {
      await queue.start();
      await queue.enqueueDownload(
        serverId: 'p1',
        share: 'media',
        remotePath: 'a.mkv',
        fileName: 'a.mkv',
      );
      await pumpEventQueue();
      final before = controller.latest!.revision;

      await controller.refresh();
      await pumpEventQueue();

      // A new revision even though nothing changed: that is the point --
      // it makes the UI re-read a database the service may have written to.
      expect(controller.latest!.revision, greaterThan(before));
    });
  });

  group('ServiceTransferController', () {
    late List<Object> sent;
    late List<void Function(Object)> listeners;
    late ServiceTransferController controller;

    setUp(() {
      sent = [];
      listeners = [];
      controller = ServiceTransferController(
        send: sent.add,
        addListener: listeners.add,
        removeListener: listeners.remove,
      );
    });

    tearDown(() => controller.dispose());

    void deliver(Object data) {
      for (final listener in listeners.toList()) {
        listener(data);
      }
    }

    test('every command goes down the channel', () async {
      await controller.enqueueDownload(
        serverId: 'p1',
        share: 'media',
        remotePath: 'a.mkv',
        fileName: 'a.mkv',
        totalBytes: 10,
      );
      await controller.pause('t1');
      await controller.resume('t2');
      await controller.cancel('t3');
      await controller.pauseAll();
      await controller.resumeAll();
      await controller.cancelAll();
      await controller.refresh();

      final kinds = sent.map((m) => TransferCommand.fromWire(m)!.kind).toList();
      expect(kinds, [
        TransferCommandKind.enqueueDownload,
        TransferCommandKind.pause,
        TransferCommandKind.resume,
        TransferCommandKind.cancel,
        TransferCommandKind.pauseAll,
        TransferCommandKind.resumeAll,
        TransferCommandKind.cancelAll,
        TransferCommandKind.refresh,
      ]);
    });

    test('retry is a resume, named for the UI', () async {
      await controller.retry('t1');

      final command = TransferCommand.fromWire(sent.single)!;
      expect(command.kind, TransferCommandKind.resume);
      expect(command.id, 't1');
    });

    test('an event from the service becomes a stream event', () async {
      final seen = <TransferEvent>[];
      final sub = controller.events.listen(seen.add);
      addTearDown(sub.cancel);

      deliver(
        const TransferEvent(revision: 4, snapshot: QueueSnapshot.idle).toWire(),
      );
      await pumpEventQueue();

      expect(seen.single.revision, 4);
      expect(controller.latest!.revision, 4);
    });

    test('a message from somewhere else is ignored', () async {
      final seen = <TransferEvent>[];
      final sub = controller.events.listen(seen.add);
      addTearDown(sub.cancel);

      // The plugin gives one data channel per service, so anything else using
      // it lands here too. It must not become a snapshot or an error.
      deliver('a plugin said hello');
      deliver(<String, Object?>{'something': 'else'});
      await pumpEventQueue();

      expect(seen, isEmpty);
      expect(controller.latest, isNull);
    });

    test('a stale event does not undo a newer one', () async {
      final seen = <int>[];
      final sub = controller.events.listen((e) => seen.add(e.revision));
      addTearDown(sub.cancel);

      deliver(
        const TransferEvent(revision: 9, snapshot: QueueSnapshot.idle).toWire(),
      );
      deliver(
        const TransferEvent(revision: 3, snapshot: QueueSnapshot.idle).toWire(),
      );
      await pumpEventQueue();

      // Progress going backwards on screen is the failure this prevents.
      expect(seen, [9]);
      expect(controller.latest!.revision, 9);
    });

    test('a send that throws does not reach the caller', () async {
      final throwing = ServiceTransferController(
        send: (_) => throw StateError('the service is gone'),
        addListener: listeners.add,
        removeListener: listeners.remove,
      );
      addTearDown(throwing.dispose);

      // The service can stop between the tap and the send -- its 6 h dataSync
      // budget, or the platform reclaiming it. The command is lost, the queue
      // in the database is not, and the user is not shown a crash.
      await expectLater(throwing.pause('t1'), completes);
    });

    test('dispose takes its listener off the channel', () async {
      expect(listeners, hasLength(1));
      await controller.dispose();
      expect(listeners, isEmpty);
    });
  });
}
