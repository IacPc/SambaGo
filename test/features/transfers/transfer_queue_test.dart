// The scheduler. The interesting cases are the concurrent ones: two things
// deciding to start the same item, a worker finishing as the user cancels,
// and the network dropping mid-transfer.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/credential_store.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/servers/data/server_repository.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/features/transfers/application/download_destination.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/application/transfer_sessions.dart';
import 'package:samba_go/features/transfers/data/transfer_repository.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

import '../../support/fake_connectivity.dart';
import '../../support/platform_stubs.dart';

/// Hands out one fake session for every server.
class FakeSessions implements TransferSessions {
  new(this.repository);

  final FakeSmbRepository repository;
  Failure? failure;
  int openCount = 0;

  @override
  Future<Result<SmbRepository>> sessionFor(
    String serverId,
    String share,
  ) async {
    openCount++;
    if (failure case final f?) return Err(f);
    return Ok(repository);
  }

  @override
  Future<void> closeAll() async {}
}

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

void main() {
  late Directory root;
  late Directory partDir;
  late Directory outDir;
  late AppDatabase db;
  late TransferRepository transfers;
  late ServerRepository servers;
  late FakeSmbRepository smb;
  late FakeSessions sessions;
  late FakeConnectivity connectivity;
  late TransferQueue queue;
  var queueBuilt = false;

  Uint8List pattern(int size) =>
      Uint8List.fromList([for (var i = 0; i < size; i++) i % 251]);

  /// Builds the queue under test, replacing any earlier one.
  ///
  /// Disposing the previous queue is not tidiness: a queue left alive keeps
  /// scheduling against the same database, so two of them race over the same
  /// rows and the suite fails in ways that vanish when a test is run alone.
  Future<void> build({int concurrency = 2, Duration? chunkDelay}) async {
    if (queueBuilt) await queue.dispose();
    queueBuilt = true;
    smb = FakeSmbRepository(
      chunkSize: 1024,
      chunkDelay: chunkDelay ?? Duration.zero,
    );
    sessions = FakeSessions(smb);
    queue = TransferQueue(
      repository: transfers,
      sessions: sessions,
      partDirectory: partDir,
      uploadSource: stubUploadSource(partDir),
      destination: () => DirectoryDestination(directory: outDir),
      concurrency: concurrency,
      connectivity: connectivity,
    );
  }

  setUp(() async {
    root = Directory.systemTemp.createTempSync('sambago_queue_test');
    partDir = Directory('${root.path}/parts')..createSync();
    outDir = Directory('${root.path}/out')..createSync();
    db = AppDatabase.memory();
    transfers = DriftTransferRepository(database: db);
    servers = DriftServerRepository(
      database: db,
      credentialStore: _NoCredentials(),
    );
    await servers.save(
      const ServerProfile(id: 's1', displayName: 'NAS', host: 'nas.local'),
    );
    connectivity = FakeConnectivity();
    await build();
  });

  tearDown(() async {
    if (queueBuilt) await queue.dispose();
    connectivity.dispose();
    await db.close();
    root.deleteSync(recursive: true);
  });

  Future<TransferItem> enqueue({String name = 'a.mp4', int size = 4000}) {
    smb.addNode(name, FakeNode.file(bytes: pattern(size)));
    return queue.enqueueDownload(
      serverId: 's1',
      share: 'media',
      remotePath: name,
      fileName: name,
    );
  }

  /// Waits until [test] holds, or fails after a generous timeout.
  Future<void> waitFor(Future<bool> Function() test, {String? reason}) async {
    for (var i = 0; i < 400; i++) {
      if (await test()) return;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    fail(reason ?? 'condition never became true');
  }

  Future<TransferState?> stateOf(String id) async =>
      (await transfers.load(id))?.state;

  /// A local file to upload, with position-dependent bytes in it.
  File localFile(String name, {int size = 4000}) =>
      File('${root.path}/$name')..writeAsBytesSync(pattern(size));

  Future<TransferItem> enqueueUpload({
    String name = 'up.mp4',
    String remotePath = 'incoming/up.mp4',
    int size = 4000,
    ConflictPolicy conflict = ConflictPolicy.fail,
  }) => queue.enqueueUpload(
    serverId: 's1',
    share: 'media',
    remotePath: remotePath,
    fileName: name,
    localTarget: localFile(name, size: size).path,
    conflict: conflict,
  );

  group('uploads share the one queue', () {
    test('an upload runs through the same scheduler and completes', () async {
      await queue.start();
      final item = await enqueueUpload();

      await waitFor(
        () async => await stateOf(item.id) == TransferState.completed,
      );
      final parsed = SmbPath.parseOrThrow('incoming/up.mp4');
      expect(smb.nodeAt(parsed)?.bytes, equals(pattern(4000)));
    });

    test('a download and an upload run side by side', () async {
      await queue.start();
      final down = await enqueue(name: 'down.mp4');
      final up = await enqueueUpload();

      await waitFor(
        () async =>
            await stateOf(down.id) == TransferState.completed &&
            await stateOf(up.id) == TransferState.completed,
        reason: 'both directions should finish',
      );
    });

    test('an upload records its direction, so a restart runs the right '
        'worker', () async {
      final item = await enqueueUpload();

      final reloaded = await transfers.load(item.id);
      expect(reloaded!.direction, TransferDirection.upload);
      expect(reloaded.localTarget, isNotNull);
    });
  });

  group('upload conflicts', () {
    setUp(() {
      smb.addNode('incoming/up.mp4', FakeNode.text('already here'));
    });

    test('a collision fails the item rather than guessing', () async {
      await queue.start();
      final item = await enqueueUpload();

      await waitFor(() async => await stateOf(item.id) == TransferState.failed);
      final failed = await transfers.load(item.id);
      expect(failed!.failure?.kind, SmbFailureKind.alreadyExists);
      // What the transfers screen looks for to show the dialog instead of a
      // retry button.
      expect(failed.needsConflictChoice, isTrue);
    });

    test('the stored policy survives a reload, which is the point of '
        'storing it', () async {
      final item = await enqueueUpload(conflict: ConflictPolicy.keepBoth);

      final reloaded = await transfers.load(item.id);
      expect(reloaded!.conflict, ConflictPolicy.keepBoth);
    });

    test('resolving a conflict re-runs it with the chosen policy', () async {
      await queue.start();
      final item = await enqueueUpload();
      await waitFor(() async => await stateOf(item.id) == TransferState.failed);

      final requeued = await queue.resolveConflict(
        item.id,
        ConflictPolicy.keepBoth,
      );

      expect(requeued, isNotNull);
      await waitFor(
        () async => await stateOf(item.id) == TransferState.completed,
        reason: 'the answered item should run',
      );
      final written = await transfers.load(item.id);
      expect(written!.remotePath, 'incoming/up (1).mp4');
      // And the original is still there, which is what "keep both" means.
      expect(
        smb.nodeAt(SmbPath.parseOrThrow('incoming/up.mp4'))?.bytes,
        equals(FakeNode.text('already here').bytes),
      );
    });

    test('resolving clears the failure, so the row stops asking', () async {
      await queue.start();
      final item = await enqueueUpload();
      await waitFor(() async => await stateOf(item.id) == TransferState.failed);

      final requeued = await queue.resolveConflict(
        item.id,
        ConflictPolicy.overwrite,
      );

      expect(requeued!.failure, isNull);
      expect(requeued.needsConflictChoice, isFalse);
    });

    test('resolving an item that has gone returns null', () async {
      expect(await queue.resolveConflict('nope', ConflictPolicy.skip), isNull);
    });

    test('resolving a completed item is refused', () async {
      await queue.start();
      final item = await enqueueUpload(remotePath: 'incoming/fresh.mp4');
      await waitFor(
        () async => await stateOf(item.id) == TransferState.completed,
      );

      // A finished transfer is not a question waiting to be answered, and
      // re-running it would upload the file a second time.
      expect(
        await queue.resolveConflict(item.id, ConflictPolicy.overwrite),
        isNull,
      );
    });

    test('a skip completes without touching the file', () async {
      await queue.start();
      final item = await enqueueUpload(conflict: ConflictPolicy.skip);

      await waitFor(
        () async => await stateOf(item.id) == TransferState.completed,
      );
      expect(
        smb.nodeAt(SmbPath.parseOrThrow('incoming/up.mp4'))?.bytes,
        equals(FakeNode.text('already here').bytes),
      );
    });
  });

  group('starting', () {
    test('is idempotent', () async {
      await queue.start();
      await queue.start();
      expect(queue.isStarted, isTrue);
    });

    test('recovers an item left running by a dead process', () async {
      // Section 4.3's acceptance test, at the queue level.
      final item = await enqueue();
      await transfers.transition(item.id, TransferState.running);
      await transfers.recordProgress(item.id, 1000);

      await queue.start();

      await waitFor(
        () async => await stateOf(item.id) == TransferState.completed,
        reason: 'the recovered item should run to completion',
      );
      expect(
        File('${outDir.path}/a.mp4').lengthSync(),
        4000,
        reason: 'and resume rather than restart',
      );
    });

    test('does nothing until started', () async {
      await enqueue();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(queue.runningCount, 0);
      expect(outDir.listSync(), isEmpty);
    });
  });

  group('running', () {
    test('a download completes and lands in the destination', () async {
      await queue.start();
      final item = await enqueue();
      await waitFor(
        () async => await stateOf(item.id) == TransferState.completed,
      );
      expect(File('${outDir.path}/a.mp4').readAsBytesSync(), pattern(4000));
    });

    test('the completed item records where it was published', () async {
      await queue.start();
      final item = await enqueue();
      await waitFor(
        () async => await stateOf(item.id) == TransferState.completed,
      );
      expect((await transfers.load(item.id))!.localTarget, endsWith('a.mp4'));
    });

    test('never exceeds its concurrency', () async {
      await build(chunkDelay: const Duration(milliseconds: 4));
      await queue.start();
      for (var i = 0; i < 6; i++) {
        await enqueue(name: 'f$i.mp4', size: 20000);
      }

      var peak = 0;
      for (var i = 0; i < 200; i++) {
        peak = peak > queue.runningCount ? peak : queue.runningCount;
        if (queue.runningCount == 0 && i > 10) break;
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(peak, lessThanOrEqualTo(2));
      expect(peak, 2, reason: 'and should actually use both slots');
    });

    test('runs every queued item eventually', () async {
      await queue.start();
      final ids = <String>[];
      for (var i = 0; i < 5; i++) {
        ids.add((await enqueue(name: 'f$i.mp4', size: 2000)).id);
      }
      await waitFor(() async {
        for (final id in ids) {
          if (await stateOf(id) != TransferState.completed) return false;
        }
        return true;
      }, reason: 'all five should finish');
    });

    test('runs items in queue order', () async {
      await build(concurrency: 1, chunkDelay: const Duration(milliseconds: 2));
      await queue.start();
      final first = await enqueue(name: 'first.mp4', size: 6000);
      final second = await enqueue(name: 'second.mp4', size: 6000);

      await waitFor(
        () async => await stateOf(first.id) == TransferState.completed,
      );
      expect(
        await stateOf(second.id),
        isNot(TransferState.completed),
        reason: 'the second waits its turn',
      );
    });
  });

  group('failures', () {
    test('a missing file fails the item without stopping the queue', () async {
      await queue.start();
      final bad = await queue.enqueueDownload(
        serverId: 's1',
        share: 'media',
        remotePath: 'nope.mp4',
        fileName: 'nope.mp4',
      );
      final good = await enqueue(name: 'good.mp4');

      await waitFor(() async => await stateOf(bad.id) == TransferState.failed);
      await waitFor(
        () async => await stateOf(good.id) == TransferState.completed,
        reason: 'one failure must not stop the rest',
      );
    });

    test('the failure is stored so the user can see why', () async {
      await queue.start();
      final bad = await queue.enqueueDownload(
        serverId: 's1',
        share: 'media',
        remotePath: 'nope.mp4',
        fileName: 'nope.mp4',
      );
      await waitFor(() async => await stateOf(bad.id) == TransferState.failed);
      expect((await transfers.load(bad.id))!.failure, isNotNull);
    });

    test('a session that cannot be opened fails the item', () async {
      sessions.failure = const MissingTransferServerFailure();
      await queue.start();
      final item = await enqueue();
      await waitFor(() async => await stateOf(item.id) == TransferState.failed);
    });

    test(
      'a connection loss parks the item for the network, not as failed',
      () async {
        // Section 4.3: airplane mode shows "waiting for network" and then
        // resumes automatically. Marking it failed would need a manual retry.
        smb
          ..addNode('a.mp4', FakeNode.file(bytes: pattern(40000)))
          ..fault = const FakeFault(afterBytes: 2048, occurrences: 99);
        await queue.start();
        final item = await queue.enqueueDownload(
          serverId: 's1',
          share: 'media',
          remotePath: 'a.mp4',
          fileName: 'a.mp4',
        );

        await waitFor(
          () async => await stateOf(item.id) == TransferState.waitingForNetwork,
        );
      },
    );
  });

  group('user actions', () {
    test('pause stops a running transfer', () async {
      await build(chunkDelay: const Duration(milliseconds: 4));
      await queue.start();
      final item = await enqueue(size: 40000);
      await waitFor(() async => queue.runningCount == 1);

      await queue.pause(item.id);

      await waitFor(() async => await stateOf(item.id) == TransferState.paused);
      expect(File('${outDir.path}/a.mp4').existsSync(), isFalse);
    });

    test('a paused transfer keeps its partial file and its progress', () async {
      await build(chunkDelay: const Duration(milliseconds: 4));
      await queue.start();
      final item = await enqueue(size: 40000);
      await waitFor(() async => (await transfers.load(item.id))!.bytesDone > 0);
      await queue.pause(item.id);
      await waitFor(() async => await stateOf(item.id) == TransferState.paused);

      expect((await transfers.load(item.id))!.bytesDone, greaterThan(0));
      expect(File('${partDir.path}/${item.id}.part').existsSync(), isTrue);
    });

    test('resume finishes a paused transfer', () async {
      await build(chunkDelay: const Duration(milliseconds: 4));
      await queue.start();
      final item = await enqueue(size: 30000);
      await waitFor(() async => (await transfers.load(item.id))!.bytesDone > 0);
      await queue.pause(item.id);
      await waitFor(() async => await stateOf(item.id) == TransferState.paused);

      await queue.resume(item.id);

      await waitFor(
        () async => await stateOf(item.id) == TransferState.completed,
      );
      expect(File('${outDir.path}/a.mp4').readAsBytesSync(), pattern(30000));
    });

    test('cancel discards the partial file', () async {
      await build(chunkDelay: const Duration(milliseconds: 4));
      await queue.start();
      final item = await enqueue(size: 40000);
      await waitFor(() async => queue.runningCount == 1);

      await queue.cancel(item.id);

      await waitFor(
        () async => await stateOf(item.id) == TransferState.cancelled,
      );
      await waitFor(
        () async => !File('${partDir.path}/${item.id}.part').existsSync(),
        reason: 'section 4.3: no partial file left behind',
      );
    });

    test('a cancelled item is not resurrected by its own worker', () async {
      // The race worth testing: cancel lands while the worker is finishing.
      await build(chunkDelay: const Duration(milliseconds: 2));
      await queue.start();
      final item = await enqueue(size: 8000);
      await waitFor(() async => queue.runningCount == 1);
      await queue.cancel(item.id);

      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(await stateOf(item.id), TransferState.cancelled);
    });

    test('retry re-runs a failed item', () async {
      await queue.start();
      final item = await queue.enqueueDownload(
        serverId: 's1',
        share: 'media',
        remotePath: 'late.mp4',
        fileName: 'late.mp4',
      );
      await waitFor(() async => await stateOf(item.id) == TransferState.failed);

      // The file appears, and the user retries.
      smb.addNode('late.mp4', FakeNode.file(bytes: pattern(2000)));
      await queue.retry(item.id);

      await waitFor(
        () async => await stateOf(item.id) == TransferState.completed,
      );
    });

    test('a completed item cannot be restarted', () async {
      await queue.start();
      final item = await enqueue();
      await waitFor(
        () async => await stateOf(item.id) == TransferState.completed,
      );
      await queue.resume(item.id);
      expect(await stateOf(item.id), TransferState.completed);
    });
  });

  group('batch actions', () {
    test('pauseAll stops everything unfinished', () async {
      await build(concurrency: 1, chunkDelay: const Duration(milliseconds: 4));
      await queue.start();
      final ids = <String>[];
      for (var i = 0; i < 4; i++) {
        ids.add((await enqueue(name: 'f$i.mp4', size: 20000)).id);
      }
      await waitFor(() async => queue.runningCount == 1);

      await queue.pauseAll();

      await waitFor(() async {
        for (final id in ids) {
          if (await stateOf(id) != TransferState.paused) return false;
        }
        return true;
      }, reason: 'every item should end up paused');
    });

    test('resumeAll restarts what was paused', () async {
      await build(chunkDelay: const Duration(milliseconds: 2));
      await queue.start();
      final ids = <String>[];
      for (var i = 0; i < 3; i++) {
        ids.add((await enqueue(name: 'f$i.mp4', size: 8000)).id);
      }
      await queue.pauseAll();
      await waitFor(() async {
        for (final id in ids) {
          if (await stateOf(id) != TransferState.paused) return false;
        }
        return true;
      });

      await queue.resumeAll();

      await waitFor(() async {
        for (final id in ids) {
          if (await stateOf(id) != TransferState.completed) return false;
        }
        return true;
      }, reason: 'all three should finish');
    });

    test('cancelAll leaves no partial files', () async {
      await build(concurrency: 1, chunkDelay: const Duration(milliseconds: 4));
      await queue.start();
      for (var i = 0; i < 3; i++) {
        await enqueue(name: 'f$i.mp4', size: 20000);
      }
      await waitFor(() async => queue.runningCount == 1);

      await queue.cancelAll();

      await waitFor(
        () async => partDir.listSync().isEmpty,
        reason: 'every partial file should be gone',
      );
    });

    test('cancelAll leaves completed items alone', () async {
      await queue.start();
      final done = await enqueue(name: 'done.mp4', size: 1000);
      await waitFor(
        () async => await stateOf(done.id) == TransferState.completed,
      );

      await queue.cancelAll();
      expect(await stateOf(done.id), TransferState.completed);
    });
  });

  group('connectivity', () {
    test('the baseline event does not stop anything', () async {
      // The plugin emits the current state on subscribe. Treating that as a
      // change would park every transfer the moment the queue starts.
      await queue.start();
      connectivity.emitBaseline();
      final item = await enqueue();
      await waitFor(
        () async => await stateOf(item.id) == TransferState.completed,
      );
    });

    test('going offline parks running and queued items', () async {
      await build(concurrency: 1, chunkDelay: const Duration(milliseconds: 4));
      await queue.start();
      connectivity.emitBaseline();
      final running = await enqueue(size: 40000);
      final waiting = await enqueue(name: 'b.mp4', size: 40000);
      await waitFor(() async => queue.runningCount == 1);

      connectivity.goOffline();

      await waitFor(
        () async =>
            await stateOf(running.id) == TransferState.waitingForNetwork &&
            await stateOf(waiting.id) == TransferState.waitingForNetwork,
        reason: 'both should wait, not just the running one',
      );
    });

    test('coming back online resumes them without the user asking', () async {
      await build(chunkDelay: const Duration(milliseconds: 2));
      await queue.start();
      connectivity.emitBaseline();
      final item = await enqueue(size: 20000);
      await waitFor(() async => queue.runningCount == 1);
      connectivity.goOffline();
      await waitFor(
        () async => await stateOf(item.id) == TransferState.waitingForNetwork,
      );

      connectivity.goOnline();

      await waitFor(
        () async => await stateOf(item.id) == TransferState.completed,
        reason: 'section 4.3: then resumes automatically',
      );
    });

    test('a change of network retries what was waiting', () async {
      // Wi-Fi to mobile data and back never passes through "none", so there
      // is no "network back" to wake anything parked on the way.
      await queue.start();
      connectivity
        ..emitBaseline()
        ..goMobile();
      final item = await enqueue();
      await waitFor(
        () async => await stateOf(item.id) == TransferState.completed,
      );
      await transfers.save(
        (await transfers.load(item.id))!
            .copyWith(state: TransferState.waitingForNetwork, bytesDone: 0),
      );

      connectivity.goOnline();

      await waitFor(
        () async => await stateOf(item.id) == TransferState.completed,
      );
    });

    test('a repeated event of the same state changes nothing', () async {
      await build(chunkDelay: const Duration(milliseconds: 4));
      await queue.start();
      connectivity.emitBaseline();
      final item = await enqueue(size: 20000);
      await waitFor(() async => queue.runningCount == 1);

      // Wi-Fi reconnecting to a different access point looks like this.
      connectivity
        ..goOnline()
        ..goOnline();

      await waitFor(
        () async => await stateOf(item.id) == TransferState.completed,
      );
    });
  });

  group('stop', () {
    test('leaves running items paused, not lost', () async {
      // `Service.onTimeout` has seconds to checkpoint; section 6.2 wants
      // items marked so the user can continue them.
      await build(chunkDelay: const Duration(milliseconds: 4));
      await queue.start();
      final item = await enqueue(size: 40000);
      await waitFor(() async => queue.runningCount == 1);

      await queue.stop();

      expect(await stateOf(item.id), TransferState.paused);
      expect(queue.runningCount, 0);
      expect(queue.isStarted, isFalse);
    });

    test('keeps the partial file so a resume is cheap', () async {
      await build(chunkDelay: const Duration(milliseconds: 4));
      await queue.start();
      final item = await enqueue(size: 40000);
      await waitFor(() async => (await transfers.load(item.id))!.bytesDone > 0);

      await queue.stop();
      expect(File('${partDir.path}/${item.id}.part').existsSync(), isTrue);
    });

    test('a stopped queue starts nothing new', () async {
      await queue.start();
      await queue.stop();
      await enqueue();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(queue.runningCount, 0);
    });
  });

  group('snapshots', () {
    test('report an idle queue as empty', () async {
      await queue.start();
      final snapshot = await queue.snapshots.first;
      expect(snapshot.isEmpty, isTrue);
      expect(snapshot.isBusy, isFalse);
    });

    test('count what is waiting and what is running', () async {
      await build(concurrency: 1, chunkDelay: const Duration(milliseconds: 4));
      await queue.start();
      for (var i = 0; i < 3; i++) {
        await enqueue(name: 'f$i.mp4', size: 20000);
      }

      await waitFor(() async => queue.runningCount == 1);
      final snapshot = await queue.snapshots.first;
      expect(snapshot.running, hasLength(1));
      expect(snapshot.isBusy, isTrue);
      expect(snapshot.activeCount, 3);
    });

    test('aggregate progress stays within 0 and 1', () async {
      await build(chunkDelay: const Duration(milliseconds: 2));
      await queue.start();
      await enqueue(size: 20000);
      await enqueue(name: 'b.mp4', size: 20000);

      final seen = <double>[];
      final sub = queue.snapshots.listen((s) {
        final f = s.fraction;
        if (f != null) seen.add(f);
      });
      await waitFor(() async => queue.runningCount == 0 && seen.length > 3);
      await sub.cancel();

      expect(seen, isNotEmpty);
      expect(seen.every((f) => f >= 0 && f <= 1), isTrue);
    });
  });
}
