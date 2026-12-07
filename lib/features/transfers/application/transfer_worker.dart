/// The seam between the queue and whatever actually moves the bytes.
library;

import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/application/download_destination.dart';
import 'package:samba_go/features/transfers/application/upload_worker.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/features/transfers/domain/transfer_progress.dart';
import 'package:samba_go/smb/cancel_token.dart';

/// Reports progress as a transfer runs.
typedef TransferProgressCallback = void Function(
  int bytesDone,
  int? totalBytes,
  TransferRate rate,
);

/// What a worker decided to do about an existing `.part` file.
///
/// Downloads only; an upload has nothing local to resume from.
enum ResumeDecision {
  /// No partial file, so the download starts at zero.
  fresh,

  /// The partial file matches the remote file; continue from its length.
  resumed,

  /// The partial file describes a file that has changed; start over.
  restarted,
}

/// The outcome of one transfer attempt, in either direction.
///
/// One type for both, so the queue's `_run` does not branch: it saves
/// `outcome.item` and is done. The direction-specific fields are nullable
/// because only one direction fills them, and they exist for the tests and
/// the log rather than for the queue.
final class TransferOutcome {
  /// Creates an outcome.
  const new({
    required this.item,
    this.decision,
    this.published,
    this.restartReason,
    this.uploadResolution,
    this.remotePathWritten,
  });

  /// The item, with its final progress and state.
  final TransferItem item;

  /// What a download did about the partial file.
  final ResumeDecision? decision;

  /// Where a downloaded file ended up, when it completed.
  final PublishedFile? published;

  /// Why a download restarted, when it did.
  final RestartReason? restartReason;

  /// What an upload did about an existing file at the destination.
  final UploadResolution? uploadResolution;

  /// The remote path an upload actually wrote, which differs from the one
  /// asked for under `ConflictPolicy.keepBoth`.
  final String? remotePathWritten;
}

/// Moves one queue item's bytes.
///
/// The queue holds this rather than a `DownloadWorker`, so adding uploads did
/// not mean teaching the scheduler a second shape. Both implementations are
/// handed an item and return either a finished item or a failure; neither
/// knows about the database, the foreground service or the UI.
abstract interface class TransferWorker {
  /// Runs [item] to completion, or returns why it could not.
  ///
  /// [onProgress] is called at most once per the worker's progress interval.
  Future<Result<TransferOutcome>> run(
    TransferItem item, {
    TransferProgressCallback? onProgress,
    CancelToken? cancel,
  });
}
