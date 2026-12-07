/// Where Android puts a finished download.
library;

import 'dart:io';

import 'package:flutter/services.dart' show PlatformException;
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:saf_stream/saf_stream.dart';
import 'package:saf_util/saf_util.dart';
import 'package:samba_go/core/mime_map.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/application/download_destination.dart';
import 'package:samba_go/platform/downloads_publisher.dart';

/// Publishes into the Downloads collection through MediaStore.
///
/// Section 4.3's first Android option, and the default from API 29. The bytes
/// never cross the platform channel: the finished `.part` path goes over, and
/// `MediaStoreWriter.kt` copies it stream to stream (section 3.2). See
/// docs/decisions/0012-publishing-downloads.md.
final class MediaStoreDestination implements DownloadDestination {
  /// Creates a destination over [publisher].
  new({DownloadsPublisher? publisher, this.subdirectory})
    : _publisher = publisher ?? PigeonDownloadsPublisher();

  final DownloadsPublisher _publisher;

  /// A folder under `Download/`, or `null` for Downloads itself.
  final String? subdirectory;

  static final _log = Logger('transfers.destination.mediastore');

  @override
  String get describe => 'mediastore';

  @override
  Future<Result<PublishedFile>> publish({
    required File partFile,
    required String fileName,
  }) async {
    try {
      final name = await uniqueName(fileName);
      final result = await _publisher.publishToDownloads(
        sourcePath: partFile.path,
        fileName: name,
        mimeType: MimeMap.contentType(name),
        subdirectory: subdirectory,
      );
      _log.fine('published through MediaStore');
      // A content URI, not a path: `File(location)` on this would fail, which
      // is what `isPath` exists to stop a caller doing.
      return Ok(PublishedFile(location: result.uri, isPath: false));
    } on PlatformException catch (e) {
      // The Kotlin side has already deleted any half-written row and left the
      // `.part` file in place, so this is retryable without re-fetching.
      return Err(
        StorageFailure(
          message: 'Could not save the file to Downloads',
          // `e.message` is this app's own Kotlin text, which names no path.
          technicalDetail: e.message ?? e.code,
          isRetryable: true,
        ),
      );
    }
  }

  @override
  Future<String> uniqueName(String fileName) async {
    // Asked rather than assumed, because MediaStore silently renames a
    // colliding file and the app would then show a name that is not the one
    // on disk. Doing it here keeps the `name (1).ext` form section 4.3 asks
    // for instead of the `name (1)` MediaStore produces.
    if (!await _publisher.downloadsContains(fileName, subdirectory)) {
      return fileName;
    }
    final stem = p.basenameWithoutExtension(fileName);
    final extension = p.extension(fileName);
    for (var n = 1; n <= 9999; n++) {
      final candidate = '$stem ($n)$extension';
      if (!await _publisher.downloadsContains(candidate, subdirectory)) {
        return candidate;
      }
    }
    return '$stem (${DateTime.now().millisecondsSinceEpoch})$extension';
  }
}

/// Publishes into a folder the user picked through the system picker.
///
/// Section 4.3's second Android option. `saf_stream.pasteLocalFile` does the
/// copy natively from the local path into the tree, so again no bytes cross
/// the channel.
final class SafDestination implements DownloadDestination {
  /// Creates a destination writing into the tree at [treeUri].
  new({required this.treeUri, SafStream? stream})
    : _stream = stream ?? SafStream();

  /// The persisted `content://` tree URI of the chosen folder.
  final String treeUri;

  final SafStream _stream;

  static final _log = Logger('transfers.destination.saf');

  @override
  String get describe => 'saf';

  @override
  Future<Result<PublishedFile>> publish({
    required File partFile,
    required String fileName,
  }) async {
    try {
      // `overwrite: false` makes SAF pick a free name rather than replacing a
      // file the user already had, which is the "keep both" policy downloads
      // use. The name it actually chose comes back in the result.
      final created = await _stream.pasteLocalFile(
        partFile.path,
        treeUri,
        fileName,
        MimeMap.contentType(fileName),
        overwrite: false,
      );
      // `pasteLocalFile` copies rather than moves, so the source is still
      // there and section 4.3's "leave the part file deleted on success"
      // is this app's job.
      if (partFile.existsSync()) await partFile.delete();
      _log.fine('published into the chosen folder');
      return Ok(
        PublishedFile(location: created.uri.toString(), isPath: false),
      );
    } on PlatformException catch (e) {
      return Err(
        StorageFailure(
          message: 'Could not save the file to that folder',
          technicalDetail: e.message ?? e.code,
          isRetryable: true,
        ),
      );
    }
  }

  @override
  Future<String> uniqueName(String fileName) async =>
      // SAF resolves collisions itself when `overwrite` is false, and it is
      // the only party that can see the folder's contents without a listing
      // round trip per candidate.
      fileName;
}

/// Asks the user for a download folder, and says whether one still works.
///
/// An interface because the resolver's hardest case is a folder whose
/// permission has been revoked, and that is not a state a test can arrange on
/// a real picker.
abstract interface class DownloadFolderPicker {
  /// Asks the user for a folder, returning `null` when they cancel.
  Future<String?> pick();

  /// Whether the folder at [treeUri] can still be written to.
  Future<bool> stillGranted(String treeUri);
}

/// Picks and remembers the folder a user chose for downloads.
///
/// Separate from the destinations themselves so that the UI can offer the
/// picker without depending on how a transfer publishes.
final class SafFolderPicker implements DownloadFolderPicker {
  /// Creates a picker.
  new({SafUtil? util}) : _util = util ?? SafUtil();

  final SafUtil _util;

  /// Asks the user for a folder and persists the permission to reach it.
  ///
  /// Returns the tree URI, or `null` when the user cancelled. Section 4.3
  /// requires the URI permission to be persisted, or the folder stops being
  /// reachable after a restart.
  @override
  Future<String?> pick() async {
    final chosen = await _util.pickDirectory(
      writePermission: true,
      persistablePermission: true,
    );
    return chosen?.uri;
  }

  /// Whether [treeUri] can still be written to.
  ///
  /// A persisted permission survives a restart but not the user revoking it,
  /// the folder being deleted, or the SD card being removed, and a transfer
  /// that discovers this at publish time has already moved every byte.
  @override
  Future<bool> stillGranted(String treeUri) =>
      _util.hasPersistedPermission(treeUri, checkWrite: true);
}
