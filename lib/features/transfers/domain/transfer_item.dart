/// One queued transfer, and the rules about how it may move between states.
library;

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_repository.dart';

part 'transfer_item.freezed.dart';

/// Which way the bytes go.
enum TransferDirection {
  /// From the server to this device.
  download,

  /// From this device to the server.
  upload;

  /// The stable string stored in the database.
  ///
  /// A name rather than the enum index, for the reason given on
  /// `ServerRows.minimumDialect`: an index is a promise about declaration
  /// order that a later edit would quietly break.
  String get wireName => switch (this) {
    TransferDirection.download => 'download',
    TransferDirection.upload => 'upload',
  };

  /// Parses [value], or returns `null` when this build does not know it.
  static TransferDirection? fromWire(String value) => switch (value) {
    'download' => TransferDirection.download,
    'upload' => TransferDirection.upload,
    _ => null,
  };
}

/// Where a transfer is in its life.
///
/// Section 4.3 names these: queued, running, paused, waiting-for-network,
/// failed, completed, cancelled.
enum TransferState {
  /// Waiting for a worker slot.
  queued,

  /// Moving bytes right now.
  running,

  /// Stopped by the user, resumable.
  paused,

  /// Stopped because there is no usable network, resumable automatically.
  waitingForNetwork,

  /// Stopped by an error, retryable.
  failed,

  /// Finished, with every byte verified.
  completed,

  /// Abandoned by the user. Not resumable.
  cancelled;

  /// The stable string stored in the database.
  String get wireName => switch (this) {
    TransferState.queued => 'queued',
    TransferState.running => 'running',
    TransferState.paused => 'paused',
    TransferState.waitingForNetwork => 'waiting_for_network',
    TransferState.failed => 'failed',
    TransferState.completed => 'completed',
    TransferState.cancelled => 'cancelled',
  };

  /// Parses [value], or returns `null` when this build does not know it.
  static TransferState? fromWire(String value) => switch (value) {
    'queued' => TransferState.queued,
    'running' => TransferState.running,
    'paused' => TransferState.paused,
    'waiting_for_network' => TransferState.waitingForNetwork,
    'failed' => TransferState.failed,
    'completed' => TransferState.completed,
    'cancelled' => TransferState.cancelled,
    _ => null,
  };

  /// Whether this state will never change again without the user asking.
  bool get isTerminal => switch (this) {
    TransferState.completed || TransferState.cancelled => true,
    _ => false,
  };

  /// Whether the scheduler should pick this item up when a slot is free.
  bool get isRunnable => this == TransferState.queued;

  /// Whether bytes are moving.
  bool get isActive => this == TransferState.running;

  /// Whether the item is stopped but could continue.
  bool get isResumable => switch (this) {
    TransferState.paused ||
    TransferState.waitingForNetwork ||
    TransferState.failed => true,
    _ => false,
  };

  /// The states this one may legally become.
  ///
  /// Spelled out rather than left to each call site. A queue is a state
  /// machine driven from several directions at once -- the user pausing, a
  /// worker finishing, connectivity dropping, the service being killed -- and
  /// the bug those produce is a `completed` item quietly going back to
  /// `running`, or a `cancelled` one resurrecting. Every move goes through
  /// [canBecome], and [TransferItem.transitionTo] refuses the rest.
  Set<TransferState> get allowedNext => switch (this) {
    TransferState.queued => {
      TransferState.running,
      TransferState.paused,
      TransferState.waitingForNetwork,
      TransferState.cancelled,
      // A worker can fail before it moves a byte, e.g. the file is gone.
      TransferState.failed,
    },
    TransferState.running => {
      TransferState.completed,
      TransferState.failed,
      TransferState.paused,
      TransferState.waitingForNetwork,
      TransferState.cancelled,
      // Re-queued when the process dies mid-transfer; see
      // `TransferRepository.recoverInterrupted`.
      TransferState.queued,
    },
    TransferState.paused => {TransferState.queued, TransferState.cancelled},
    TransferState.waitingForNetwork => {
      TransferState.queued,
      TransferState.paused,
      TransferState.cancelled,
    },
    TransferState.failed => {TransferState.queued, TransferState.cancelled},
    // Terminal. A finished transfer is history, not a thing to restart: the
    // user enqueues a new one instead, which keeps the record of what
    // happened honest.
    TransferState.completed => <TransferState>{},
    TransferState.cancelled => <TransferState>{},
  };

  /// Whether this state may become [next].
  bool canBecome(TransferState next) => allowedNext.contains(next);
}

/// Why a resumed download had to start over.
enum RestartReason {
  /// The remote file's size no longer matches what was partially fetched.
  sizeChanged,

  /// The remote file's modification time moved.
  modifiedTimeChanged,

  /// The `.part` file is missing or shorter than the recorded progress.
  partFileUnusable;

  /// A short phrase for the log. Never includes a path.
  String get describe => switch (this) {
    RestartReason.sizeChanged => 'remote size changed',
    RestartReason.modifiedTimeChanged => 'remote mtime changed',
    RestartReason.partFileUnusable => 'part file unusable',
  };
}

/// A single item in the transfer queue.
///
/// Section 4.3 fixes the fields: direction, server, remote path, local path or
/// URI, size, mtime, bytes done, state, error.
@freezed
abstract class TransferItem with _$TransferItem {
  /// Creates a queue item.
  const factory({
    required String id,
    required TransferDirection direction,
    required String serverId,
    required String share,

    /// The path within [share], without a leading separator.
    required String remotePath,

    /// The name to give the finished file.
    required String fileName,
    required DateTime createdAt,

    /// Where the bytes land. For a download before publication this is the
    /// app-private `.part` file's directory; afterwards it is the published
    /// location, which on Android may be a `content://` URI rather than a
    /// path.
    String? localTarget,

    /// The remote file's size in bytes, or `null` until it has been stat'ed.
    int? totalBytes,

    /// The remote file's last-modified time, used to validate a resume.
    DateTime? remoteModified,

    /// Why the item failed, when it did.
    SmbFailure? failure,
    DateTime? startedAt,
    DateTime? finishedAt,
    @Default(0) int bytesDone,
    @Default(TransferState.queued) TransferState state,

    /// The user's ordering within the queue; lower runs first.
    @Default(0) int queuePosition,

    /// What to do if an upload's destination already exists.
    ///
    /// Stored rather than passed in at run time, because the user answers
    /// the conflict dialog once and the upload it applies to may not start
    /// for minutes -- and may outlive the process. Unused by downloads,
    /// which keep both by construction (ADR 0012).
    @Default(ConflictPolicy.fail) ConflictPolicy conflict,
  }) = _TransferItem;

  /// Lets this class carry getters and methods of its own, which freezed
  /// only permits when there is a constructor like this one to attach them
  /// to.
  const new _();

  /// Whether the total size is known, which is what makes a percentage
  /// meaningful.
  bool get hasKnownSize => totalBytes != null && totalBytes! > 0;

  /// How far along, from 0 to 1, or `null` when the size is unknown.
  ///
  /// Clamped: a server that reports a smaller size than it then sends should
  /// not produce a progress bar past its end.
  double? get fraction =>
      hasKnownSize ? (bytesDone / totalBytes!).clamp(0.0, 1.0) : null;

  /// Bytes still to move, or `null` when the size is unknown.
  int? get bytesRemaining =>
      hasKnownSize ? (totalBytes! - bytesDone).clamp(0, totalBytes!) : null;

  /// Whether this item has moved every byte it was expecting to.
  bool get isByteComplete => hasKnownSize && bytesDone >= totalBytes!;

  /// Whether this item is an upload waiting on the user's conflict choice.
  ///
  /// The queue reports a collision by failing the item with
  /// [SmbFailureKind.alreadyExists] and leaving it in the database, so the
  /// question survives the app being killed mid-answer. The transfers screen
  /// turns these into the dialog rather than into a retry button, because
  /// retrying with the same policy would fail the same way.
  bool get needsConflictChoice =>
      direction == TransferDirection.upload &&
      state == TransferState.failed &&
      failure?.kind == SmbFailureKind.alreadyExists;

  /// The item in [next], or `null` when that move is not legal.
  ///
  /// Returning `null` rather than throwing: a queue receives genuinely racing
  /// requests -- the user taps cancel as the last byte arrives -- and the
  /// loser of that race is not a programming error. Callers that do treat it
  /// as one say so themselves.
  TransferItem? transitionTo(TransferState next, {DateTime? now}) {
    if (state == next) return this;
    if (!state.canBecome(next)) return null;
    final at = now ?? DateTime.now();
    return copyWith(
      state: next,
      startedAt: next == TransferState.running ? (startedAt ?? at) : startedAt,
      finishedAt: next.isTerminal || next == TransferState.failed
          ? at
          : finishedAt,
      // A failure describes the attempt that produced it, so moving out of
      // `failed` clears it rather than leaving a stale reason attached to an
      // item that is queued again.
      failure: next == TransferState.failed ? failure : null,
    );
  }
}
