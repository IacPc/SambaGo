/// Where an upload's bytes come from, and how they are made readable.
library;

import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:saf_stream/saf_stream.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_path.dart';

/// A local file an upload can read, and how to let go of it afterwards.
final class PreparedUpload {
  /// Creates a prepared upload.
  const new({
    required this.path,
    required this.sizeBytes,
    required this.describe,
    this.onDispose,
  });

  /// Called by [dispose]; set when something was staged.
  final Future<void> Function()? onDispose;

  /// A real filesystem path. `dart_smb2` opens a path, not a stream.
  final String path;

  /// How many bytes [path] holds, read now rather than trusted from the item.
  final int sizeBytes;

  /// What to record as the item's local target.
  ///
  /// The *original* path or URI, not [path]: a staged copy is deleted when
  /// the upload ends, so storing it would leave the queue pointing at
  /// nothing.
  final String describe;

  /// Releases anything staged for this upload.
  Future<void> dispose() async {
    await onDispose?.call();
  }
}

/// Turns a queue item's local target into something readable.
///
/// A seam because the three cases are genuinely different: a path from the
/// file picker needs nothing, a `content://` URI from the share sheet has to
/// be copied out natively, and a test needs neither.
abstract interface class UploadSource {
  /// Prepares [item]'s local bytes, or says why it could not.
  Future<Result<PreparedUpload>> prepare(TransferItem item);
}

/// The real source: a path when it is one, a native copy when it is a URI.
final class PlatformUploadSource implements UploadSource {
  /// Creates a source staging into [stagingDirectory].
  new({required this.stagingDirectory, SafStream? saf})
    : _saf = saf ?? SafStream();

  /// Where a `content://` URI is copied to before it is sent.
  ///
  /// Application support rather than cache, for the reason given in
  /// `TransferRuntimeBuilder`: the OS empties the cache under pressure, and
  /// doing that mid-upload would fail a transfer that was going fine.
  final Directory stagingDirectory;

  final SafStream _saf;

  static final _log = Logger('transfers.upload.source');

  /// Whether [target] names a path this process can open directly.
  static bool isLocalPath(String target) => !target.contains('://');

  @override
  Future<Result<PreparedUpload>> prepare(TransferItem item) async {
    final target = item.localTarget;
    if (target == null || target.isEmpty) {
      return const Err(
        InvalidPathFailure(
          message: 'That upload has no file to send',
          technicalDetail: 'the queued upload has no local source',
        ),
      );
    }

    if (isLocalPath(target)) return await _fromPath(target);
    return await _fromUri(item, target);
  }

  Future<Result<PreparedUpload>> _fromPath(String path) async {
    final file = File(path);
    if (!file.existsSync()) {
      return Err(
        SmbFailure.of(
          SmbFailureKind.notFound,
          // No path: section 5 keeps user paths out of diagnostics.
          technicalDetail: 'the file chosen for upload is no longer there',
        ),
      );
    }
    return Ok(
      PreparedUpload(path: path, sizeBytes: file.lengthSync(), describe: path),
    );
  }

  Future<Result<PreparedUpload>> _fromUri(TransferItem item, String uri) async {
    // Copied natively, URI to file, with no bytes crossing the platform
    // channel -- section 3.2. It does mean a second copy on disk for as long
    // as the upload runs, which is in KNOWN_LIMITATIONS.md.
    if (!stagingDirectory.existsSync()) {
      await stagingDirectory.create(recursive: true);
    }
    // Named from the item id: two share-sheet uploads of files with the same
    // name must not stage over each other.
    final staged = File(p.join(stagingDirectory.path, '${item.id}.upload'));
    try {
      await _saf.copyToLocalFile(uri, staged.path);
    } on Object catch (error) {
      _log.warning('cannot read the shared file: ${error.runtimeType}');
      await _quietlyDelete(staged);
      return Err(
        SmbFailure.of(
          SmbFailureKind.accessDenied,
          technicalDetail:
              'the app no longer has permission to read the shared file',
        ),
      );
    }

    if (!staged.existsSync()) {
      return const Err(
        StorageFailure(
          message: 'That file could not be read',
          technicalDetail: 'the shared file could not be staged',
          isRetryable: true,
        ),
      );
    }

    return Ok(
      PreparedUpload(
        path: staged.path,
        sizeBytes: staged.lengthSync(),
        // The URI, so a retry after a restart knows where to look again.
        describe: uri,
        onDispose: () => _quietlyDelete(staged),
      ),
    );
  }

  static Future<void> _quietlyDelete(File file) async {
    try {
      if (file.existsSync()) await file.delete();
    } on Object catch (error) {
      // A staged copy left behind costs disk, not correctness, and failing
      // the upload over it would be worse.
      _log.fine('could not remove a staged upload: ${error.runtimeType}');
    }
  }
}
