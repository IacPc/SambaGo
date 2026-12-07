/// The wire format between the UI isolate and the transfer service isolate.
///
/// Section 3.3 has the UI talk to the background host "through
/// ports/messages", and the two are separate Flutter engines: only simple
/// types survive the crossing, so every message here is a `Map` of strings,
/// numbers and booleans. Encoding and decoding live together, in one file, so
/// that a field cannot be added to one side alone.
library;

import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/features/transfers/domain/transfer_progress.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// What the UI can ask a running service to do.
enum TransferCommandKind {
  /// Add a download to the queue.
  enqueueDownload,

  /// Add an upload to the queue.
  enqueueUpload,

  /// Re-queue a stalled upload with a conflict policy the user chose.
  resolveConflict,

  /// Pause one item.
  pause,

  /// Return one item to the queue.
  resume,

  /// Cancel one item and discard its partial file.
  cancel,

  /// Pause everything running or waiting.
  pauseAll,

  /// Resume everything paused, and retry what failed.
  resumeAll,

  /// Cancel everything unfinished.
  cancelAll,

  /// Send a snapshot back without changing anything.
  ///
  /// The UI asks for this when it comes to the foreground, because the
  /// service only emits on change and the app may have been away for the
  /// whole of a transfer.
  refresh;

  /// The stable string on the wire.
  String get wireName => switch (this) {
    TransferCommandKind.enqueueDownload => 'enqueue_download',
    TransferCommandKind.enqueueUpload => 'enqueue_upload',
    TransferCommandKind.resolveConflict => 'resolve_conflict',
    TransferCommandKind.pause => 'pause',
    TransferCommandKind.resume => 'resume',
    TransferCommandKind.cancel => 'cancel',
    TransferCommandKind.pauseAll => 'pause_all',
    TransferCommandKind.resumeAll => 'resume_all',
    TransferCommandKind.cancelAll => 'cancel_all',
    TransferCommandKind.refresh => 'refresh',
  };

  /// Parses [value], or returns `null` when this build does not know it.
  static TransferCommandKind? fromWire(String value) => switch (value) {
    'enqueue_download' => TransferCommandKind.enqueueDownload,
    'enqueue_upload' => TransferCommandKind.enqueueUpload,
    'resolve_conflict' => TransferCommandKind.resolveConflict,
    'pause' => TransferCommandKind.pause,
    'resume' => TransferCommandKind.resume,
    'cancel' => TransferCommandKind.cancel,
    'pause_all' => TransferCommandKind.pauseAll,
    'resume_all' => TransferCommandKind.resumeAll,
    'cancel_all' => TransferCommandKind.cancelAll,
    'refresh' => TransferCommandKind.refresh,
    _ => null,
  };
}

/// One instruction from the UI to the service.
final class TransferCommand {
  /// Creates a command.
  const new({
    required this.kind,
    this.id,
    this.serverId,
    this.share,
    this.remotePath,
    this.fileName,
    this.totalBytes,
    this.remoteModifiedMillis,
    this.localTarget,
    this.conflict,
  });

  /// The key naming the kind on the wire.
  static const kindKey = 'cmd';

  /// The command.
  final TransferCommandKind kind;

  /// The item this applies to, for the single-item commands.
  final String? id;

  /// The saved server a new download comes from.
  final String? serverId;

  /// Its share.
  final String? share;

  /// Its path within the share.
  final String? remotePath;

  /// The name to give the finished file.
  final String? fileName;

  /// The size the browser already knew, so the queue need not re-stat.
  final int? totalBytes;

  /// The mtime the browser already knew, in UTC milliseconds.
  final int? remoteModifiedMillis;

  /// An upload's local path or `content://` URI.
  ///
  /// A path, never bytes: section 3.2 forbids pushing file contents across a
  /// platform channel, and this crossing is the same kind of boundary.
  final String? localTarget;

  /// The conflict policy, for an upload or a resolution.
  final ConflictPolicy? conflict;

  /// This command as a map of primitives.
  Map<String, Object?> toWire() => <String, Object?>{
    kindKey: kind.wireName,
    if (id != null) 'id': id,
    if (serverId != null) 'serverId': serverId,
    if (share != null) 'share': share,
    if (remotePath != null) 'remotePath': remotePath,
    if (fileName != null) 'fileName': fileName,
    if (totalBytes != null) 'totalBytes': totalBytes,
    if (remoteModifiedMillis != null) 'remoteModified': remoteModifiedMillis,
    if (localTarget != null) 'localTarget': localTarget,
    if (conflict != null) 'conflict': conflict!.wireName,
  };

  /// Reads a command from [wire], or returns `null` when it is not one.
  ///
  /// Returns `null` rather than throwing because this parses whatever the
  /// platform hands the service, which includes messages from other senders:
  /// `flutter_foreground_task` has one data channel per service, and a
  /// message that is not a transfer command is not an error.
  static TransferCommand? fromWire(Object? wire) {
    if (wire is! Map) return null;
    final raw = wire[kindKey];
    if (raw is! String) return null;
    final kind = TransferCommandKind.fromWire(raw);
    if (kind == null) return null;
    return TransferCommand(
      kind: kind,
      id: wire['id'] as String?,
      serverId: wire['serverId'] as String?,
      share: wire['share'] as String?,
      remotePath: wire['remotePath'] as String?,
      fileName: wire['fileName'] as String?,
      totalBytes: (wire['totalBytes'] as num?)?.toInt(),
      remoteModifiedMillis: (wire['remoteModified'] as num?)?.toInt(),
      localTarget: wire['localTarget'] as String?,
      // An unknown policy from a later build reads as absent rather than as
      // a guess, and the queue's own default then applies.
      conflict: switch (wire['conflict']) {
        final String name => ConflictPolicy.fromWire(name),
        _ => null,
      },
    );
  }
}

/// What the service sends back: a snapshot, and a revision to re-read on.
///
/// The revision exists because the UI and the service hold separate database
/// connections. SQLite shows each of them the other's committed writes, but
/// drift only re-runs a stream query for writes made through its own
/// instance, so the UI would otherwise never notice the service changing a
/// row. A revision that increases on every change is the nudge it needs, and
/// it is one integer rather than the whole queue on every progress tick.
final class TransferEvent {
  /// Creates an event.
  const new({required this.snapshot, required this.revision});

  /// The key naming an event on the wire.
  static const revisionKey = 'rev';

  /// Live counts, rates and the running items.
  final QueueSnapshot snapshot;

  /// Increases whenever the service has written to the queue.
  final int revision;

  /// This event as a map of primitives.
  Map<String, Object?> toWire() => <String, Object?>{
    revisionKey: revision,
    'queued': snapshot.queued,
    'waiting': snapshot.waitingForNetwork,
    'paused': snapshot.paused,
    'failed': snapshot.failed,
    'bytesDone': snapshot.bytesDone,
    'bytesTotal': snapshot.bytesTotal,
    'rate': snapshot.combinedRate,
    'running': [
      for (final r in snapshot.running)
        <String, Object?>{
          'id': r.item.id,
          'fileName': r.item.fileName,
          'bytesDone': r.item.bytesDone,
          if (r.item.totalBytes != null) 'totalBytes': r.item.totalBytes,
          'rate': r.rate.bytesPerSecond,
          if (r.rate.eta != null) 'etaMs': r.rate.eta!.inMilliseconds,
        },
    ],
  };

  /// Reads an event from [wire], or returns `null` when it is not one.
  static TransferEvent? fromWire(Object? wire) {
    if (wire is! Map) return null;
    final revision = wire[revisionKey];
    if (revision is! num) return null;
    final running = <RunningTransfer>[];
    for (final raw in (wire['running'] as List? ?? const [])) {
      if (raw is! Map) continue;
      final id = raw['id'];
      if (id is! String) continue;
      final etaMs = (raw['etaMs'] as num?)?.toInt();
      running.add(
        RunningTransfer(
          // Only the fields a progress row shows are carried. The rest of the
          // item is read from the database, which is the record of what a
          // transfer *is*; this message is about what it is doing now.
          item: TransferItem(
            id: id,
            direction: TransferDirection.download,
            serverId: '',
            share: '',
            remotePath: '',
            fileName: raw['fileName'] as String? ?? '',
            createdAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
            bytesDone: (raw['bytesDone'] as num?)?.toInt() ?? 0,
            totalBytes: (raw['totalBytes'] as num?)?.toInt(),
            state: TransferState.running,
          ),
          rate: TransferRate(
            bytesPerSecond: (raw['rate'] as num?)?.toDouble() ?? 0,
            eta: etaMs == null ? null : Duration(milliseconds: etaMs),
          ),
        ),
      );
    }
    return TransferEvent(
      revision: revision.toInt(),
      snapshot: QueueSnapshot(
        running: running,
        queued: (wire['queued'] as num?)?.toInt() ?? 0,
        waitingForNetwork: (wire['waiting'] as num?)?.toInt() ?? 0,
        paused: (wire['paused'] as num?)?.toInt() ?? 0,
        failed: (wire['failed'] as num?)?.toInt() ?? 0,
        bytesDone: (wire['bytesDone'] as num?)?.toInt() ?? 0,
        bytesTotal: (wire['bytesTotal'] as num?)?.toInt() ?? 0,
        combinedRate: (wire['rate'] as num?)?.toDouble() ?? 0,
      ),
    );
  }
}
