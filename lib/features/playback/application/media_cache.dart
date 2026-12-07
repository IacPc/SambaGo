/// The on-disk cache for files opened in another app.
library;

import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:samba_go/smb/smb_path.dart';

/// A file held in the cache.
@immutable
final class CachedFile {
  /// Creates a record.
  const new({
    required this.file,
    required this.sizeBytes,
    required this.modified,
  });

  /// Where the bytes are.
  final File file;

  /// How big it is.
  final int sizeBytes;

  /// The remote file's modification time when it was cached.
  final DateTime modified;

  /// The path the operating system knows it by.
  String get path => file.path;
}

/// An LRU cache of files downloaded so another app can open them.
///
/// Section 4.4.3: gallery apps generally refuse `http` URLs, so an image or a
/// PDF is downloaded to the cache and handed over as a `content://` URI. The
/// cap is from the same section -- "LRU with a size cap (default 500 MB,
/// configurable)".
///
/// Eviction is by last *access*, not by last write: a wallpaper the user opens
/// every day should outlive a one-off PDF downloaded after it. `File.stat`
/// gives both, and `accessed` is what this reads.
///
/// The cache key carries the remote file's size and mtime, so a file changed
/// on the server is a miss rather than a stale hit. That is the same identity
/// the proxy's registry uses, for the same reason.
final class MediaCache {
  /// Creates a cache under [directory].
  new({required this.directory, this.maxBytes = defaultMaxBytes});

  /// Section 4.4.3's default cap.
  static const int defaultMaxBytes = 500 * 1024 * 1024;

  /// Where cached files live.
  final Directory directory;

  /// The cap, in bytes. Exceeding it evicts the least recently used.
  final int maxBytes;

  static final _log = Logger('playback.cache');

  /// The name a file with this identity is cached under.
  ///
  /// Not the file's own name: two folders can both hold `IMG_0001.jpg`, and
  /// the extension has to survive because the receiving app sniffs it.
  @visibleForTesting
  String keyFor({
    required String poolKey,
    required SmbPath path,
    required int size,
    required DateTime modified,
  }) {
    final stamp = modified.toUtc().millisecondsSinceEpoch;
    final identity = '$poolKey|${path.libraryPath}|$size|$stamp';
    // A hash rather than the path: a share-relative path can be longer than a
    // filesystem allows, and can hold characters a filename cannot.
    final digest = identity.hashCode.toUnsigned(32).toRadixString(36);
    final extension = p.extension(path.libraryPath);
    return '$digest-$size$extension';
  }

  /// The cached file for this identity, or null when there is none.
  ///
  /// A hit also touches the file, so that reading it counts as use for the
  /// LRU. Section 4.4.3's cache is meant to make reopening the same image
  /// instant, which only works if reopening keeps it alive.
  Future<CachedFile?> lookup({
    required String poolKey,
    required SmbPath path,
    required int size,
    required DateTime modified,
  }) async {
    final file = fileFor(
      poolKey: poolKey,
      path: path,
      size: size,
      modified: modified,
    );
    if (!file.existsSync()) return null;
    final stat = file.statSync();
    if (stat.size != size) {
      // A partial download left behind by a killed process. Not a hit: the
      // receiving app would show a truncated image.
      _log.fine('discarding a short cache entry');
      await _delete(file);
      return null;
    }
    await _touch(file);
    return CachedFile(file: file, sizeBytes: stat.size, modified: modified);
  }

  /// Where a file with this identity belongs, whether or not it exists.
  File fileFor({
    required String poolKey,
    required SmbPath path,
    required int size,
    required DateTime modified,
  }) => File(
    p.join(
      directory.path,
      keyFor(poolKey: poolKey, path: path, size: size, modified: modified),
    ),
  );

  /// Records that [file] was just written, and evicts down to the cap.
  Future<void> admit(File file) async {
    await _touch(file);
    await evict();
  }

  /// How many bytes the cache holds.
  Future<int> sizeBytes() async {
    var total = 0;
    for (final entity in await _entries()) {
      total += entity.statSync().size;
    }
    return total;
  }

  /// Evicts least-recently-used files until the cache is within its cap.
  ///
  /// Returns the files removed, newest-evicted last.
  Future<List<String>> evict() async {
    final entries = await _entries();
    var total = 0;
    final byAccess = <(DateTime, File, int)>[];
    for (final file in entries) {
      final stat = file.statSync();
      total += stat.size;
      byAccess.add((stat.accessed, file, stat.size));
    }
    if (total <= maxBytes) return const [];

    byAccess.sort((a, b) => a.$1.compareTo(b.$1));
    final removed = <String>[];
    for (final (_, file, size) in byAccess) {
      if (total <= maxBytes) break;
      await _delete(file);
      removed.add(p.basename(file.path));
      total -= size;
    }
    if (removed.isNotEmpty) {
      _log.info('evicted ${removed.length} cached files');
    }
    return removed;
  }

  /// Deletes everything. "Clear cache" in settings (section 4.4.3).
  ///
  /// Returns how many bytes were freed.
  Future<int> clear() async {
    var freed = 0;
    for (final file in await _entries()) {
      freed += file.statSync().size;
      await _delete(file);
    }
    return freed;
  }

  Future<List<File>> _entries() async {
    if (!directory.existsSync()) return const [];
    return directory
        .listSync()
        .whereType<File>()
        // A `.part` is an unfinished download, not a cache entry: it is owned
        // by whoever is writing it and must not be evicted under them.
        .where((f) => !f.path.endsWith('.part'))
        .toList();
  }

  Future<void> _touch(File file) async {
    try {
      // `setLastAccessed` rather than rewriting: the point is to move the file
      // in the LRU order without reading or copying it.
      file.setLastAccessedSync(DateTime.now());
    } on FileSystemException catch (e) {
      // Some filesystems mount `noatime` and refuse this. The cache then
      // evicts by whatever atime the platform does keep, which is worse but
      // not wrong -- so this is not an error the user should see.
      _log.fine('could not touch a cache entry: ${e.osError?.errorCode}');
    }
  }

  Future<void> _delete(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      // Being read by another app through the FileProvider. It will be
      // evicted on the next pass.
    }
  }
}
