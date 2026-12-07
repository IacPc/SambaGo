/// Reads and writes the transfer queue.
library;

import 'dart:math';

import 'package:drift/drift.dart';
import 'package:logging/logging.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// The queue, as the rest of the app sees it.
abstract interface class TransferRepository {
  /// Every item, queue order first, newest last.
  Stream<List<TransferItem>> watchAll();

  /// Items that are not finished or abandoned.
  Stream<List<TransferItem>> watchActive();

  /// Every item, once.
  Future<List<TransferItem>> loadAll();

  /// One item, or `null` when it is not there.
  Future<TransferItem?> load(String id);

  /// Adds [item] to the end of the queue and returns it as stored.
  Future<TransferItem> enqueue(TransferItem item);

  /// Writes [item] over the stored row.
  Future<void> save(TransferItem item);

  /// Advances [id]'s progress to [bytesDone], without touching anything else.
  Future<void> recordProgress(String id, int bytesDone);

  /// Moves [id] to [state], returning the stored item or `null` if the move
  /// was not legal or the item is gone.
  Future<TransferItem?> transition(
    String id,
    TransferState state, {
    SmbFailure? failure,
  });

  /// Removes [id].
  Future<void> remove(String id);

  /// Removes every item in a terminal state.
  Future<int> clearFinished();

  /// Re-queues anything left `running` by a process that died.
  ///
  /// Returns how many items were recovered.
  Future<int> recoverInterrupted();

  /// The next free queue position.
  Future<int> nextQueuePosition();

  /// A fresh identifier.
  String newId();
}

/// A [TransferRepository] over the drift database.
final class DriftTransferRepository implements TransferRepository {
  /// Creates a repository over [database].
  new({required AppDatabase database, Random? random})
    : _db = database,
      _random = random ?? Random.secure();

  final AppDatabase _db;
  final Random _random;
  static final _log = Logger('transfers.repository');

  @override
  String newId() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// The ordering the user sees: queue position, then age.
  ///
  /// `createdAt` breaks ties rather than the id, so two items enqueued
  /// together by a batch action keep the order they were added in.
  static final List<OrderClauseGenerator<$TransferRowsTable>> _ordering = [
    (t) => OrderingTerm(expression: t.queuePosition),
    (t) => OrderingTerm(expression: t.createdAt),
  ];

  @override
  Stream<List<TransferItem>> watchAll() => (_db.select(
    _db.transferRows,
  )..orderBy(_ordering)).watch().map((rows) => rows.map(_toItem).toList());

  @override
  Stream<List<TransferItem>> watchActive() {
    final terminal = [
      TransferState.completed.wireName,
      TransferState.cancelled.wireName,
    ];
    return (_db.select(_db.transferRows)
          ..where((t) => t.state.isNotIn(terminal))
          ..orderBy(_ordering))
        .watch()
        .map((rows) => rows.map(_toItem).toList());
  }

  @override
  Future<List<TransferItem>> loadAll() async {
    final rows = await (_db.select(_db.transferRows)..orderBy(_ordering)).get();
    return rows.map(_toItem).toList();
  }

  @override
  Future<TransferItem?> load(String id) async {
    final row = await (_db.select(
      _db.transferRows,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _toItem(row);
  }

  @override
  Future<TransferItem> enqueue(TransferItem item) async {
    final positioned = item.queuePosition == 0
        ? item.copyWith(queuePosition: await nextQueuePosition())
        : item;
    await _db.into(_db.transferRows).insert(_toRow(positioned));
    return positioned;
  }

  @override
  Future<void> save(TransferItem item) async {
    await _db.update(_db.transferRows).replace(_toRow(item));
  }

  @override
  Future<void> recordProgress(String id, int bytesDone) async {
    // A targeted update rather than a full row write. Progress arrives many
    // times a second per item, and replacing the whole row would race a
    // concurrent state change -- the user pausing the item -- and overwrite
    // it with the state this worker last read.
    await (_db.update(_db.transferRows)..where((t) => t.id.equals(id))).write(
      TransferRowsCompanion(bytesDone: Value(bytesDone)),
    );
  }

  @override
  Future<TransferItem?> transition(
    String id,
    TransferState state, {
    SmbFailure? failure,
  }) => _db.transaction(() async {
    // Read, decide and write inside one transaction: the legality of a move
    // depends on the state now, and two callers deciding from the same stale
    // read is exactly how a cancelled item comes back to life.
    final current = await load(id);
    if (current == null) return null;
    final next = current.transitionTo(state);
    if (next == null) {
      _log.fine(
        'refused ${current.state.wireName} -> ${state.wireName} '
        'for ${_shortId(id)}',
      );
      return null;
    }
    final withFailure = failure != null && state == TransferState.failed
        ? next.copyWith(failure: failure)
        : next;
    await save(withFailure);
    return withFailure;
  });

  @override
  Future<void> remove(String id) async {
    await (_db.delete(_db.transferRows)..where((t) => t.id.equals(id))).go();
  }

  @override
  Future<int> clearFinished() {
    final terminal = [
      TransferState.completed.wireName,
      TransferState.cancelled.wireName,
    ];
    return (_db.delete(
      _db.transferRows,
    )..where((t) => t.state.isIn(terminal))).go();
  }

  @override
  Future<int> recoverInterrupted() async {
    // Anything still `running` is a lie told by a process that no longer
    // exists: nothing is moving its bytes. Section 4.3's acceptance test is
    // that relaunching resumes from the offset, so these go back to `queued`
    // with their progress intact rather than to `failed`.
    final interrupted = await (_db.select(
      _db.transferRows,
    )..where((t) => t.state.equals(TransferState.running.wireName))).get();
    if (interrupted.isEmpty) return 0;

    for (final row in interrupted) {
      await (_db.update(
        _db.transferRows,
      )..where((t) => t.id.equals(row.id))).write(
        TransferRowsCompanion(state: Value(TransferState.queued.wireName)),
      );
    }
    _log.info('re-queued ${interrupted.length} interrupted transfer(s)');
    return interrupted.length;
  }

  @override
  Future<int> nextQueuePosition() async {
    final highest = _db.transferRows.queuePosition.max();
    final row = await (_db.selectOnly(
      _db.transferRows,
    )..addColumns([highest])).getSingleOrNull();
    return (row?.read(highest) ?? -1) + 1;
  }

  /// Builds an item from a row.
  ///
  /// Every `DateTime` is converted back to UTC. drift stores one as a Unix
  /// timestamp and hands it back in the device's local zone, and Dart's
  /// `DateTime ==` compares the UTC flag as well as the instant -- so a
  /// value written as UTC would come back equal to no one, including itself.
  /// These are instants from a server, so UTC is the honest form; it also
  /// makes the mtime comparison that decides a resume independent of the
  /// device's time zone.
  TransferItem _toItem(TransferRow row) {
    // An unknown direction or state means the row was written by a later
    // build. Treat the row as something to show rather than something to
    // crash on: the user's queue is not the place to enforce our enum.
    final direction =
        TransferDirection.fromWire(row.direction) ?? TransferDirection.download;
    final state = TransferState.fromWire(row.state) ?? TransferState.failed;
    return TransferItem(
      id: row.id,
      direction: direction,
      serverId: row.serverId,
      share: row.share,
      remotePath: row.remotePath,
      localTarget: row.localTarget,
      fileName: row.fileName,
      totalBytes: row.totalBytes,
      remoteModified: row.remoteModified?.toUtc(),
      bytesDone: row.bytesDone,
      state: state,
      failure: _toFailure(row),
      queuePosition: row.queuePosition,
      createdAt: row.createdAt.toUtc(),
      startedAt: row.startedAt?.toUtc(),
      finishedAt: row.finishedAt?.toUtc(),
      // An unknown policy came from a later build. `fail` rather than a
      // guess: the alternatives either overwrite the user's file or write a
      // second copy, and neither is something to do on a shrug.
      conflict: ConflictPolicy.fromWire(row.conflict) ?? ConflictPolicy.fail,
    );
  }

  SmbFailure? _toFailure(TransferRow row) {
    final stored = row.failureKind;
    if (stored == null) return null;
    // An unrecognised kind came from a later build. `unknown` still maps to a
    // localised message, so the item reads as failed rather than as fine.
    final kind = SmbFailureKind.values.firstWhere(
      (k) => k.name == stored,
      orElse: () => SmbFailureKind.unknown,
    );
    return SmbFailure.of(
      kind,
      ntStatus: row.failureNtStatus,
      technicalDetail: row.failureDetail,
    );
  }

  TransferRow _toRow(TransferItem item) => TransferRow(
    id: item.id,
    direction: item.direction.wireName,
    serverId: item.serverId,
    share: item.share,
    remotePath: item.remotePath,
    localTarget: item.localTarget,
    fileName: item.fileName,
    totalBytes: item.totalBytes,
    remoteModified: item.remoteModified,
    bytesDone: item.bytesDone,
    state: item.state.wireName,
    failureKind: item.failure?.kind.name,
    failureNtStatus: item.failure?.ntStatus,
    failureDetail: item.failure?.technicalDetail,
    queuePosition: item.queuePosition,
    createdAt: item.createdAt,
    startedAt: item.startedAt,
    finishedAt: item.finishedAt,
    conflict: item.conflict.wireName,
  );

  /// A correlating prefix, for logs that must not carry a whole identifier.
  static String _shortId(String id) =>
      id.length <= 8 ? id : '${id.substring(0, 8)}...';
}
