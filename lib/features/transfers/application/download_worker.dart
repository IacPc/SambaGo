/// Fetches one file into an app-private `.part` file, then publishes it.
library;

import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/application/download_destination.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/features/transfers/domain/transfer_progress.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// What a worker decided to do about an existing `.part` file.
enum ResumeDecision {
  /// No partial file, so the download starts at zero.
  fresh,

  /// The partial file matches the remote file; continue from its length.
  resumed,

  /// The partial file describes a file that has changed; start over.
  restarted,
}

/// The outcome of one download attempt.
final class DownloadOutcome {
  /// Creates an outcome.
  const new({
    required this.item,
    required this.decision,
    this.published,
    this.restartReason,
  });

  /// The item, with its final progress and state.
  final TransferItem item;

  /// What the worker did about the partial file.
  final ResumeDecision decision;

  /// Where the file ended up, when it completed.
  final PublishedFile? published;

  /// Why the download restarted, when it did.
  final RestartReason? restartReason;
}

/// Reports progress as a download runs.
typedef DownloadProgress = void Function(
  int bytesDone,
  int? totalBytes,
  TransferRate rate,
);

/// Downloads one queue item.
///
/// Deliberately knows nothing about the queue, the database or the
/// foreground service. It is handed an item, an SMB session and a
/// destination, and it either fills the file or returns a failure. That makes
/// the resume rules -- the part of section 4.3 most likely to corrupt a
/// file -- testable without any of the rest.
final class DownloadWorker {
  /// Creates a worker.
  new({
    required this.session,
    required this.destination,
    required this.partDirectory,
    TransferRateTracker? rateTracker,
    this.progressInterval = const Duration(milliseconds: 250),
    this.flushEvery = 4 * 1024 * 1024,
  }) : _rate = rateTracker ?? TransferRateTracker();

  /// The SMB session to read through.
  final SmbRepository session;

  /// Where a finished file is published.
  final DownloadDestination destination;

  /// The app-private directory holding `.part` files.
  final Directory partDirectory;

  final TransferRateTracker _rate;

  /// How often progress is reported upwards.
  ///
  /// The SMB stream delivers a chunk every few hundred kilobytes, which for a
  /// fast link is hundreds of callbacks a second. Rate-limiting here rather
  /// than in each listener keeps a database write and a notification update
  /// off that path.
  final Duration progressInterval;

  /// How many bytes to buffer before forcing them to disk.
  ///
  /// Progress is only ever recorded for flushed bytes, so this also bounds
  /// how much a resume can have to re-fetch after a kill: at most this much.
  final int flushEvery;

  static final _log = Logger('transfers.download');

  /// The app-private partial file for [item].
  ///
  /// Named from the item's id rather than from the remote filename: two
  /// queued downloads of different files that happen to share a name must not
  /// write to the same partial file, and an id is also the one component
  /// guaranteed to be a legal filename on every platform.
  File partFileFor(TransferItem item) => partFileIn(partDirectory, item.id);

  /// The `.part` file for [itemId] in [directory].
  static File partFileIn(Directory directory, String itemId) =>
      File(p.join(directory.path, '$itemId.part'));

  /// Runs [item] to completion, or returns why it could not.
  ///
  /// [onProgress] is called at most once per [progressInterval].
  Future<Result<DownloadOutcome>> run(
    TransferItem item, {
    DownloadProgress? onProgress,
    CancelToken? cancel,
  }) async {
    final remote = SmbPath.parse(item.remotePath);
    if (remote case Err(:final failure)) return Err(failure);
    final path = (remote as Ok<SmbPath>).value;

    // Stat first, every time, including on a resume. The size and mtime are
    // what decide whether the bytes already on disk belong to the file still
    // on the server; taking them from the stored row would trust a snapshot
    // of unknown age.
    final stat = await session.stat(path, cancel: cancel);
    if (stat case Err(:final failure)) return Err(failure);
    final metadata = (stat as Ok<SmbStat>).value;

    if (metadata.isDirectory) {
      return const Err(
        InvalidPathFailure(
          message: 'That is a folder, not a file',
          technicalDetail: 'stat reported a directory',
        ),
      );
    }

    final partFile = partFileFor(item);
    final plan = await _planResume(
      item: item,
      partFile: partFile,
      remoteSize: metadata.size,
      remoteModified: metadata.modified,
    );

    var current = item.copyWith(
      totalBytes: metadata.size,
      remoteModified: metadata.modified,
      bytesDone: plan.startOffset,
    );

    if (plan.decision == ResumeDecision.restarted) {
      _log.info('restarting ${_short(item.id)}: ${plan.reason?.describe}');
      _rate.reset();
      if (partFile.existsSync()) await partFile.delete();
    }

    final fetched = await _fetch(
      path: path,
      partFile: partFile,
      item: current,
      startOffset: plan.startOffset,
      expectedSize: metadata.size,
      onProgress: onProgress,
      cancel: cancel,
    );
    if (fetched case Err(:final failure)) return Err(failure);
    current = (fetched as Ok<TransferItem>).value;

    // Verify the size before publishing, as section 4.3 requires. A short
    // file that is published looks finished and is not; one that is caught
    // here keeps its `.part` file and can be retried.
    final onDisk = partFile.existsSync() ? partFile.lengthSync() : 0;
    if (onDisk != metadata.size) {
      return Err(
        StorageFailure(
          message: 'The downloaded file is the wrong size',
          technicalDetail: 'expected ${metadata.size} bytes, wrote $onDisk',
        ),
      );
    }

    final published = await destination.publish(
      partFile: partFile,
      fileName: item.fileName,
    );
    if (published case Err(:final failure)) return Err(failure);
    final where = (published as Ok<PublishedFile>).value;

    final completed =
        current
            .copyWith(localTarget: where.location)
            .transitionTo(TransferState.completed) ??
        current.copyWith(
          localTarget: where.location,
          state: TransferState.completed,
        );

    return Ok(
      DownloadOutcome(
        item: completed,
        decision: plan.decision,
        published: where,
        restartReason: plan.reason,
      ),
    );
  }

  /// Decides where to start, given what is on disk and what is on the server.
  Future<_ResumePlan> _planResume({
    required TransferItem item,
    required File partFile,
    required int remoteSize,
    required DateTime remoteModified,
  }) async {
    if (!partFile.existsSync()) {
      return const _ResumePlan(decision: ResumeDecision.fresh, startOffset: 0);
    }

    final onDisk = partFile.lengthSync();
    if (onDisk == 0) {
      return const _ResumePlan(decision: ResumeDecision.fresh, startOffset: 0);
    }

    // Section 4.3: resume only when the remote size and mtime are unchanged.
    // Either having moved means the bytes on disk are from a different
    // version of the file, and appending to them would produce a file that is
    // the right length and wrong throughout -- the worst possible outcome,
    // because the size check would pass.
    final knownSize = item.totalBytes;
    if (knownSize != null && knownSize != remoteSize) {
      return const _ResumePlan(
        decision: ResumeDecision.restarted,
        startOffset: 0,
        reason: RestartReason.sizeChanged,
      );
    }

    final knownModified = item.remoteModified;
    if (knownModified != null && !_sameInstant(knownModified, remoteModified)) {
      return const _ResumePlan(
        decision: ResumeDecision.restarted,
        startOffset: 0,
        reason: RestartReason.modifiedTimeChanged,
      );
    }

    // The partial file is the authority on how much is really there, not the
    // recorded count. A kill between the write and the database update leaves
    // the file ahead; a corrupted row could leave it behind. Either way,
    // appending at the file's own length is the only offset that cannot
    // produce a hole.
    if (onDisk > remoteSize) {
      return const _ResumePlan(
        decision: ResumeDecision.restarted,
        startOffset: 0,
        reason: RestartReason.partFileUnusable,
      );
    }

    return _ResumePlan(decision: ResumeDecision.resumed, startOffset: onDisk);
  }

  /// Streams the remote file into [partFile], appending from [startOffset].
  Future<Result<TransferItem>> _fetch({
    required SmbPath path,
    required File partFile,
    required TransferItem item,
    required int startOffset,
    required int expectedSize,
    DownloadProgress? onProgress,
    CancelToken? cancel,
  }) async {
    if (startOffset >= expectedSize && expectedSize > 0) {
      // Already complete on disk. Nothing to fetch, and asking for a
      // zero-length read at EOF is a request some servers answer with an
      // error rather than an empty stream.
      return Ok(item.copyWith(bytesDone: expectedSize));
    }

    if (!partDirectory.existsSync()) {
      await partDirectory.create(recursive: true);
    }

    final sink = partFile.openSync(
      mode: startOffset > 0 ? FileMode.append : FileMode.write,
    );
    var bytesDone = startOffset;
    var sinceFlush = 0;
    var lastReport = DateTime.fromMillisecondsSinceEpoch(0);
    StreamSubscription<List<int>>? subscription;

    try {
      final completer = Completer<SmbFailure?>();
      final stream = session.openRead(
        path,
        offset: startOffset,
        cancel: cancel,
      );

      subscription = stream.listen(
        (chunk) {
          // Written synchronously, so the stream cannot outrun the disk and
          // build an unbounded buffer of a 5 GB file in memory.
          sink.writeFromSync(chunk);
          bytesDone += chunk.length;
          sinceFlush += chunk.length;

          if (sinceFlush >= flushEvery) {
            sink.flushSync();
            sinceFlush = 0;
          }

          _rate.sample(bytesDone);
          final now = DateTime.now();
          if (now.difference(lastReport) >= progressInterval) {
            lastReport = now;
            onProgress?.call(
              bytesDone,
              expectedSize,
              _rate.rateFor(expectedSize - bytesDone),
            );
          }
        },
        onError: (Object error, StackTrace stack) {
          if (!completer.isCompleted) {
            completer.complete(
              error is SmbFailure
                  ? error
                  : SmbFailure.of(
                      SmbFailureKind.unknown,
                      technicalDetail: error.runtimeType.toString(),
                      cause: error,
                    ),
            );
          }
        },
        onDone: () {
          if (!completer.isCompleted) completer.complete(null);
        },
        cancelOnError: true,
      );

      final failure = await completer.future;
      // Flush before reporting anything, so the recorded progress never
      // describes bytes that are still only in a buffer. This is what makes
      // an interrupted download resumable rather than subtly short.
      sink.flushSync();

      if (failure != null) {
        _log.fine(
          'download ${_short(item.id)} stopped at $bytesDone/$expectedSize: '
          '${failure.kind.name}',
        );
        return Err(failure);
      }

      onProgress?.call(bytesDone, expectedSize, _rate.rateFor(0));
      return Ok(item.copyWith(bytesDone: bytesDone));
    } finally {
      await subscription?.cancel();
      sink.closeSync();
    }
  }

  /// Discards the partial file for [item].
  ///
  /// Called when the user cancels: section 4.3 says a cancelled transfer
  /// leaves no partial file behind.
  Future<void> discardPartial(TransferItem item) =>
      discardPartialIn(partDirectory, item.id);

  /// Deletes the `.part` file for [itemId] in [directory].
  ///
  /// Static because this is pure filesystem work. The queue cancels items
  /// that were never running and so has no session to build a worker
  /// around; making it construct one with a session it would never read
  /// from was the alternative, and a fake collaborator existing only to
  /// satisfy a constructor is a sign the method did not belong there.
  static Future<void> discardPartialIn(
    Directory directory,
    String itemId,
  ) async {
    final file = partFileIn(directory, itemId);
    if (file.existsSync()) {
      await file.delete();
      _log.fine('discarded partial for ${_short(itemId)}');
    }
  }

  /// Whether two timestamps are the same moment, to the second.
  ///
  /// SMB carries 100-nanosecond timestamps, but a server, a filesystem and a
  /// round trip through SQLite do not all preserve that. Comparing at second
  /// resolution avoids restarting a download because the stored time differs
  /// from the live one in digits nobody set.
  static bool _sameInstant(DateTime a, DateTime b) =>
      a.toUtc().millisecondsSinceEpoch ~/ 1000 ==
      b.toUtc().millisecondsSinceEpoch ~/ 1000;

  static String _short(String id) =>
      id.length <= 8 ? id : '${id.substring(0, 8)}...';
}

/// What to do about an existing partial file.
final class _ResumePlan {
  const new({required this.decision, required this.startOffset, this.reason});

  final ResumeDecision decision;
  final int startOffset;
  final RestartReason? reason;
}
