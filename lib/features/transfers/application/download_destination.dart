/// Where a finished download is published, which differs per platform.
library;

import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:samba_go/core/result.dart';

/// A published download: where it ended up, and whether that is a path.
final class PublishedFile {
  /// Creates a record of a published file.
  const new({required this.location, required this.isPath});

  /// A filesystem path, or a `content://` URI on Android.
  final String location;

  /// Whether [location] is a filesystem path rather than a URI.
  ///
  /// The difference matters to every caller: an "open this file" intent needs
  /// a URI, and `File(location)` is a mistake on one of the two.
  final bool isPath;

  @override
  String toString() =>
      'PublishedFile(${isPath ? 'path' : 'uri'}, '
      '${location.length} chars)';
}

/// Moves a completed `.part` file to where the user can find it.
///
/// Section 4.3 gives a different answer per platform -- MediaStore, a
/// user-chosen SAF folder, legacy public storage, or the iOS Documents
/// directory -- and the download worker should not know which. Each
/// implementation takes a finished app-private file and returns where it put
/// it.
abstract interface class DownloadDestination {
  /// A short name for logs and diagnostics. Never a path.
  String get describe;

  /// Publishes [partFile] under [fileName], and returns where it landed.
  ///
  /// Implementations must leave [partFile] deleted on success. On failure
  /// they must leave it in place, so the transfer can be retried without
  /// re-fetching every byte.
  Future<Result<PublishedFile>> publish({
    required File partFile,
    required String fileName,
  });

  /// A name in this destination that is not taken, derived from [fileName].
  ///
  /// Conflict policy for downloads is "keep both" by construction: a download
  /// that silently overwrote a file the user already had would be a data-loss
  /// bug, and asking is M3's job for uploads. Returns `name (1).ext` style
  /// names, matching the spec's wording in section 4.3.
  Future<String> uniqueName(String fileName);
}

/// Publishes into a plain directory.
///
/// This is the iOS path -- the app's Documents folder, which
/// `UIFileSharingEnabled` exposes in the Files app -- and the desktop and
/// test path.
final class DirectoryDestination implements DownloadDestination {
  /// Creates a destination writing into [directory].
  new({required this.directory});

  /// Where files land.
  final Directory directory;

  static final _log = Logger('transfers.destination.directory');

  @override
  String get describe => 'directory';

  @override
  Future<Result<PublishedFile>> publish({
    required File partFile,
    required String fileName,
  }) async {
    try {
      if (!directory.existsSync()) {
        await directory.create(recursive: true);
      }
      final name = await uniqueName(fileName);
      final target = File(p.join(directory.path, name));
      try {
        await partFile.rename(target.path);
      } on FileSystemException {
        // A rename across filesystems fails with EXDEV. The app-private
        // cache and the destination are usually the same volume, but on
        // Android they need not be, and a user-chosen directory certainly
        // need not be.
        await partFile.copy(target.path);
        await partFile.delete();
      }
      _log.fine('published as $name');
      return Ok(PublishedFile(location: target.path, isPath: true));
    } on FileSystemException catch (e) {
      return Err(
        StorageFailure(
          message: 'Could not save the file',
          // `e.message` is the OS string ("No space left on device"), which
          // is useful and carries no path. `e.path` would carry one.
          technicalDetail: e.osError?.message ?? e.message,
        ),
      );
    }
  }

  @override
  Future<String> uniqueName(String fileName) async {
    if (!File(p.join(directory.path, fileName)).existsSync()) return fileName;
    final stem = p.basenameWithoutExtension(fileName);
    final extension = p.extension(fileName);
    // Bounded rather than `while (true)`: a directory that somehow has every
    // candidate taken should give a clear failure instead of spinning
    // forever holding the queue.
    for (var n = 1; n <= 9999; n++) {
      final candidate = '$stem ($n)$extension';
      if (!File(p.join(directory.path, candidate)).existsSync()) {
        return candidate;
      }
    }
    // Falling back to a timestamp rather than throwing: the user wanted the
    // file, and a name they did not choose beats no file at all.
    return '$stem (${DateTime.now().millisecondsSinceEpoch})$extension';
  }
}
