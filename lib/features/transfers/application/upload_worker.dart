/// Sends one local file to a server, applying the item's conflict policy.
library;

import 'dart:async';

import 'package:logging/logging.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/application/transfer_worker.dart';
import 'package:samba_go/features/transfers/application/upload_source.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/features/transfers/domain/transfer_progress.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// What an upload did about an existing file at the destination.
enum UploadResolution {
  /// Nothing was there.
  wroteNew,

  /// The file there was replaced.
  overwrote,

  /// Written alongside, under a free name.
  keptBoth,

  /// Left alone; the item is recorded as completed having moved no bytes.
  skipped,
}

/// Uploads one queue item.
///
/// The counterpart of `DownloadWorker`, and deliberately the same shape: it
/// is handed an item, a session and a source, and it either sends the file or
/// returns a failure. It knows nothing about the queue or the database.
///
/// Uploads do **not** resume. Section 4.3 asks for resume on downloads only,
/// and for good reason: `dart_smb2` writes to a hidden temporary name and
/// renames it into place, so an interrupted upload leaves nothing on the
/// server to continue from. An interrupted upload starts over. That is
/// recorded in `KNOWN_LIMITATIONS.md` rather than hidden.
final class UploadWorker implements TransferWorker {
  /// Creates a worker.
  new({
    required this.session,
    required this.source,
    TransferRateTracker? rateTracker,
    this.progressInterval = const Duration(milliseconds: 250),
  }) : _rate = rateTracker ?? TransferRateTracker();

  /// The SMB session to write through.
  final SmbRepository session;

  /// Where the local bytes come from.
  final UploadSource source;

  final TransferRateTracker _rate;

  /// How often progress is reported upwards.
  final Duration progressInterval;

  static final _log = Logger('transfers.upload');

  @override
  Future<Result<TransferOutcome>> run(
    TransferItem item, {
    TransferProgressCallback? onProgress,
    CancelToken? cancel,
  }) async {
    final remote = SmbPath.parse(item.remotePath);
    if (remote case Err(:final failure)) return Err(failure);
    final destination = (remote as Ok<SmbPath>).value;

    // The local file is opened through the source rather than as a path, so
    // a `content://` URI from the share sheet works the same as a file the
    // picker handed over. Resolving it can fail on its own: a URI's
    // permission is not permanent, and the user may have deleted the file
    // between queueing it and the queue reaching it.
    final prepared = await source.prepare(item);
    if (prepared case Err(:final failure)) return Err(failure);
    final local = (prepared as Ok<PreparedUpload>).value;

    try {
      final size = local.sizeBytes;
      var current = item.copyWith(totalBytes: size, bytesDone: 0);
      _rate.reset();

      var lastReport = DateTime.fromMillisecondsSinceEpoch(0);
      final sent = await session.upload(
        local.path,
        destination,
        conflict: item.conflict,
        cancel: cancel,
        onProgress: (bytesSent, total) {
          _rate.sample(bytesSent);
          current = current.copyWith(
            bytesDone: bytesSent,
            totalBytes: total > 0 ? total : current.totalBytes,
          );
          final now = DateTime.now();
          if (now.difference(lastReport) < progressInterval) return;
          lastReport = now;
          onProgress?.call(
            bytesSent,
            current.totalBytes,
            _rate.rateFor(current.bytesRemaining),
          );
        },
      );
      if (sent case Err(:final failure)) return Err(failure);
      final receipt = (sent as Ok<UploadReceipt>).value;
      final written = receipt.path;

      final resolution = _resolutionOf(asked: destination, receipt: receipt);

      if (resolution == UploadResolution.skipped) {
        _log.info('skipped ${_short(item.id)}: destination exists');
        // Completed having moved nothing. A skip the user asked for is not a
        // failure, and leaving it `running` or `failed` would either hang the
        // queue or invite a retry that skips again.
        final skipped = current.copyWith(
          bytesDone: 0,
          localTarget: local.describe,
        );
        return Ok(
          TransferOutcome(
            item:
                skipped.transitionTo(TransferState.completed) ??
                skipped.copyWith(state: TransferState.completed),
            uploadResolution: resolution,
            remotePathWritten: written.libraryPath,
          ),
        );
      }

      // Verify what arrived, as section 4.3 requires of a download and as
      // much deserves here: the library renames its temporary file into
      // place, so a short upload would look finished.
      final confirmed = await session.stat(written, cancel: cancel);
      if (confirmed case Err(:final failure)) return Err(failure);
      final remoteStat = (confirmed as Ok<SmbStat>).value;
      if (remoteStat.size != size) {
        return Err(
          StorageFailure(
            message: 'The uploaded file is the wrong size',
            technicalDetail:
                'sent $size bytes, the server reports '
                '${remoteStat.size}',
          ),
        );
      }

      final finished = current.copyWith(
        bytesDone: size,
        totalBytes: size,
        localTarget: local.describe,
        // The item now names where the bytes actually went, which for
        // `keepBoth` is not where it was queued for.
        remotePath: written.libraryPath,
        fileName: written.name,
        remoteModified: remoteStat.modified,
      );

      return Ok(
        TransferOutcome(
          item:
              finished.transitionTo(TransferState.completed) ??
              finished.copyWith(state: TransferState.completed),
          uploadResolution: resolution,
          remotePathWritten: written.libraryPath,
        ),
      );
    } finally {
      // A temporary copy made to read a `content://` URI is this worker's to
      // remove, whatever happened.
      await local.dispose();
    }
  }

  /// What the receipt says happened, in this worker's vocabulary.
  ///
  /// Every case comes off the receipt rather than off the policy: a skip and
  /// a clean write both end at the path that was asked for, and `overwrite`
  /// permits a replacement without requiring one, so inferring either from
  /// the policy would mean telling the user something that may not have
  /// happened.
  UploadResolution _resolutionOf({
    required SmbPath asked,
    required UploadReceipt receipt,
  }) {
    if (receipt.skipped) return UploadResolution.skipped;
    if (receipt.path.libraryPath != asked.libraryPath) {
      return UploadResolution.keptBoth;
    }
    return receipt.replaced
        ? UploadResolution.overwrote
        : UploadResolution.wroteNew;
  }

  static String _short(String id) =>
      id.length <= 8 ? id : '${id.substring(0, 8)}...';
}
