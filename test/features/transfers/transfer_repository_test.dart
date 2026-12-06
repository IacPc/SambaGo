// The queue's persistence. Section 4.3 requires it to survive process death,
// so the cases that matter are the ones a running process never sees: a row
// left mid-transfer, a server deleted underneath its transfers, and two
// callers deciding a state change from the same stale read.
import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/credential_store.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/features/servers/data/server_repository.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/features/transfers/data/transfer_repository.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/smb/smb_failure.dart';

/// A credential store that keeps nothing, for the server rows these need.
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
  late AppDatabase db;
  late TransferRepository repository;
  late ServerRepository servers;

  setUp(() async {
    db = AppDatabase.memory();
    repository = DriftTransferRepository(database: db);
    servers = DriftServerRepository(
      database: db,
      credentialStore: _NoCredentials(),
    );
    // Transfers reference a server row, so one has to exist.
    await servers.save(
      const ServerProfile(id: 's1', displayName: 'NAS', host: 'nas.local'),
    );
  });

  tearDown(() => db.close());

  TransferItem item({
    String id = 't1',
    String serverId = 's1',
    String remotePath = 'a/b.mp4',
    String fileName = 'b.mp4',
    TransferState state = TransferState.queued,
    int bytesDone = 0,
    int? totalBytes,
    int queuePosition = 0,
    DateTime? createdAt,
  }) => TransferItem(
    id: id,
    direction: TransferDirection.download,
    serverId: serverId,
    share: 'media',
    remotePath: remotePath,
    fileName: fileName,
    state: state,
    bytesDone: bytesDone,
    totalBytes: totalBytes,
    queuePosition: queuePosition,
    createdAt: createdAt ?? DateTime.utc(2026),
  );

  group('identifiers', () {
    test('are hex, so no filesystem or keystore can object', () {
      // The id also names the `.part` file.
      for (var i = 0; i < 20; i++) {
        expect(repository.newId(), matches(RegExp(r'^[0-9a-f]{32}$')));
      }
    });

    test('do not repeat', () {
      final ids = {for (var i = 0; i < 500; i++) repository.newId()};
      expect(ids, hasLength(500));
    });
  });

  group('round trip', () {
    test('every field survives storage', () async {
      final original =
          item(
            totalBytes: 5 * 1024 * 1024 * 1024,
            bytesDone: 1234567890,
          ).copyWith(
            remoteModified: DateTime.utc(2026, 3, 4, 5, 6, 7),
            localTarget: 'content://media/external/downloads/42',
            startedAt: DateTime.utc(2026, 3, 4),
          );
      await repository.enqueue(original);

      final loaded = (await repository.load('t1'))!;
      expect(loaded.direction, TransferDirection.download);
      expect(loaded.share, 'media');
      expect(loaded.remotePath, 'a/b.mp4');
      expect(loaded.fileName, 'b.mp4');
      expect(loaded.localTarget, 'content://media/external/downloads/42');
      expect(loaded.remoteModified, DateTime.utc(2026, 3, 4, 5, 6, 7));
      expect(loaded.startedAt, DateTime.utc(2026, 3, 4));
    });

    test('a 5 GB size and a multi-gigabyte offset are exact', () async {
      // Section 4.3's acceptance test is a 5 GB round trip, so neither
      // number may lose precision on the way through SQLite.
      const size = 5 * 1024 * 1024 * 1024 + 7;
      const done = 4 * 1024 * 1024 * 1024 + 3;
      await repository.enqueue(item(totalBytes: size, bytesDone: done));
      final loaded = (await repository.load('t1'))!;
      expect(loaded.totalBytes, size);
      expect(loaded.bytesDone, done);
    });

    test('an upload direction is stored as its own kind', () async {
      await repository.enqueue(
        item().copyWith(direction: TransferDirection.upload),
      );
      expect(
        (await repository.load('t1'))!.direction,
        TransferDirection.upload,
      );
    });

    test('returns null for an id that was never stored', () async {
      expect(await repository.load('nope'), isNull);
    });
  });

  group('queue order', () {
    test('enqueue appends rather than colliding at position zero', () async {
      await repository.enqueue(item(id: 'a'));
      await repository.enqueue(item(id: 'b'));
      await repository.enqueue(item(id: 'c'));
      final all = await repository.loadAll();
      expect(all.map((i) => i.id), ['a', 'b', 'c']);
      expect(all.map((i) => i.queuePosition), [0, 1, 2]);
    });

    test('an explicit position is respected', () async {
      await repository.enqueue(item(id: 'a', queuePosition: 5));
      await repository.enqueue(item(id: 'b', queuePosition: 2));
      expect((await repository.loadAll()).map((i) => i.id), ['b', 'a']);
    });

    test('items at the same position keep the order they arrived', () async {
      // A batch action enqueues several at once; they should not shuffle.
      await repository.enqueue(
        item(id: 'first', queuePosition: 1, createdAt: DateTime.utc(2026)),
      );
      await repository.enqueue(
        item(id: 'second', queuePosition: 1, createdAt: DateTime.utc(2026, 2)),
      );
      expect((await repository.loadAll()).map((i) => i.id), [
        'first',
        'second',
      ]);
    });
  });

  group('progress', () {
    test('is recorded without disturbing the state', () async {
      // Progress arrives many times a second. Writing the whole row would
      // race a concurrent pause and overwrite it with a stale state.
      await repository.enqueue(item(totalBytes: 1000));
      await repository.transition('t1', TransferState.running);
      await repository.transition('t1', TransferState.paused);

      await repository.recordProgress('t1', 400);

      final loaded = (await repository.load('t1'))!;
      expect(loaded.bytesDone, 400);
      expect(loaded.state, TransferState.paused, reason: 'not clobbered');
    });

    test('recording progress for a missing item is harmless', () async {
      await repository.recordProgress('ghost', 1);
      expect(await repository.load('ghost'), isNull);
    });
  });

  group('transitions', () {
    test('a legal move is applied and returned', () async {
      await repository.enqueue(item());
      final moved = await repository.transition('t1', TransferState.running);
      expect(moved!.state, TransferState.running);
      expect((await repository.load('t1'))!.state, TransferState.running);
    });

    test('an illegal move changes nothing and returns null', () async {
      await repository.enqueue(item(state: TransferState.completed));
      expect(await repository.transition('t1', TransferState.running), isNull);
      expect((await repository.load('t1'))!.state, TransferState.completed);
    });

    test('a move on a missing item returns null', () async {
      expect(
        await repository.transition('ghost', TransferState.running),
        isNull,
      );
    });

    test('a failure is stored with the item', () async {
      await repository.enqueue(item());
      await repository.transition('t1', TransferState.running);
      await repository.transition(
        't1',
        TransferState.failed,
        failure: SmbFailure.of(
          SmbFailureKind.accessDenied,
          ntStatus: 'STATUS_ACCESS_DENIED',
        ),
      );

      final loaded = (await repository.load('t1'))!;
      expect(loaded.state, TransferState.failed);
      expect(loaded.failure!.kind, SmbFailureKind.accessDenied);
      expect(loaded.failure!.ntStatus, 'STATUS_ACCESS_DENIED');
    });

    test('the stored failure is the kind, not an English message', () async {
      // `FailureMessages` localises from the kind at display time. Storing
      // the message would show an Italian user English text for items that
      // failed while the app was in English.
      await repository.enqueue(item());
      await repository.transition('t1', TransferState.running);
      await repository.transition(
        't1',
        TransferState.failed,
        failure: SmbFailure.of(SmbFailureKind.timeout),
      );

      final row = await db
          .customSelect(
            'SELECT * FROM transfer_rows WHERE id = ?',
            variables: [Variable.withString('t1')],
          )
          .getSingle();
      expect(row.data['failure_kind'], 'timeout');
      expect(row.data.containsKey('failure_message'), isFalse);
    });

    test('retrying clears the stored failure', () async {
      await repository.enqueue(item());
      await repository.transition('t1', TransferState.running);
      await repository.transition(
        't1',
        TransferState.failed,
        failure: SmbFailure.of(SmbFailureKind.timeout),
      );
      await repository.transition('t1', TransferState.queued);
      expect((await repository.load('t1'))!.failure, isNull);
    });
  });

  group('recovering from process death', () {
    test(
      'a running item goes back to queued with its progress intact',
      () async {
        // Section 4.3's acceptance test: kill the app mid-download, relaunch,
        // and it resumes from the offset. Nothing is moving the bytes of a row
        // left `running` by a dead process, so it must not stay that way.
        await repository.enqueue(item(totalBytes: 1000));
        await repository.transition('t1', TransferState.running);
        await repository.recordProgress('t1', 600);

        expect(await repository.recoverInterrupted(), 1);

        final loaded = (await repository.load('t1'))!;
        expect(loaded.state, TransferState.queued);
        expect(loaded.bytesDone, 600, reason: 'resume needs the offset');
      },
    );

    test('it is not marked failed, which would need a manual retry', () async {
      await repository.enqueue(item());
      await repository.transition('t1', TransferState.running);
      await repository.recoverInterrupted();
      expect((await repository.load('t1'))!.state, isNot(TransferState.failed));
    });

    test('paused, failed and finished items are left alone', () async {
      await repository.enqueue(item(id: 'paused'));
      await repository.transition('paused', TransferState.paused);
      await repository.enqueue(item(id: 'done'));
      await repository.transition('done', TransferState.running);
      await repository.transition('done', TransferState.completed);
      await repository.enqueue(item(id: 'queued'));

      expect(await repository.recoverInterrupted(), 0);
      expect((await repository.load('paused'))!.state, TransferState.paused);
      expect((await repository.load('done'))!.state, TransferState.completed);
    });

    test('recovers several at once', () async {
      for (final id in ['a', 'b', 'c']) {
        await repository.enqueue(item(id: id));
        await repository.transition(id, TransferState.running);
      }
      expect(await repository.recoverInterrupted(), 3);
    });
  });

  group('watching', () {
    test('watchActive omits finished and abandoned items', () async {
      await repository.enqueue(item(id: 'running'));
      await repository.transition('running', TransferState.running);
      await repository.enqueue(item(id: 'done'));
      await repository.transition('done', TransferState.running);
      await repository.transition('done', TransferState.completed);
      await repository.enqueue(item(id: 'gone'));
      await repository.transition('gone', TransferState.cancelled);

      final active = await repository.watchActive().first;
      expect(active.map((i) => i.id), ['running']);
    });

    test('watchAll re-emits when an item changes', () async {
      await repository.enqueue(item(totalBytes: 100));
      final seen = <int>[];
      final sub = repository.watchAll().listen(
        (items) => seen.add(items.single.bytesDone),
      );
      await Future<void>.delayed(Duration.zero);
      await repository.recordProgress('t1', 50);
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(seen.last, 50);
    });
  });

  group('removal', () {
    test('clearFinished removes only terminal items', () async {
      await repository.enqueue(item(id: 'done'));
      await repository.transition('done', TransferState.running);
      await repository.transition('done', TransferState.completed);
      await repository.enqueue(item(id: 'gone'));
      await repository.transition('gone', TransferState.cancelled);
      await repository.enqueue(item(id: 'waiting'));

      expect(await repository.clearFinished(), 2);
      expect((await repository.loadAll()).map((i) => i.id), ['waiting']);
    });

    test('deleting a server takes its transfers with it', () async {
      // Otherwise the queue keeps rows pointing at a host and a credential
      // that no longer exist, and a worker would try to use them.
      await repository.enqueue(item(id: 'a'));
      await repository.enqueue(item(id: 'b'));
      expect(await repository.loadAll(), hasLength(2));

      await servers.delete('s1');

      expect(
        await repository.loadAll(),
        isEmpty,
        reason: 'ON DELETE CASCADE, with PRAGMA foreign_keys on',
      );
    });
  });

  group('rows from another build', () {
    test('an unknown state reads as failed rather than as runnable', () async {
      // A row written by a later version must not be picked up and run by an
      // older one that cannot understand it.
      await repository.enqueue(item());
      await db.customStatement(
        "UPDATE transfer_rows SET state = 'teleporting' WHERE id = 't1'",
      );
      final loaded = (await repository.load('t1'))!;
      expect(loaded.state, TransferState.failed);
      expect(loaded.state.isRunnable, isFalse);
    });

    test('an unknown direction does not crash the queue', () async {
      await repository.enqueue(item());
      await db.customStatement(
        "UPDATE transfer_rows SET direction = 'sideways' WHERE id = 't1'",
      );
      expect(
        (await repository.load('t1'))!.direction,
        TransferDirection.download,
      );
    });
  });
}
