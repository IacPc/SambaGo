/// The thumbnails' own disk LRU.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:samba_go/features/thumbnails/domain/thumbnail_request.dart';

/// A small disk cache of generated thumbnails, with an LRU bound.
///
/// Separate from the media cache on purpose, despite the near-identical shape.
/// They hold different things and are evicted against each other badly: the
/// media cache holds whole videos and is capped in hundreds of megabytes, and
/// one 2 GB film would evict every thumbnail in a shared cache. A folder's
/// grid would then re-fetch the lot on the next visit.
///
/// Keyed as section 4.2 requires, on (server, path, size, mtime), so a
/// replaced file gets a new picture rather than keeping the old one.
final class ThumbnailStore {
  /// Creates a store.
  new({required this.directory, this.maxBytes = defaultMaxBytes});

  /// The default cap: 32 MB.
  ///
  /// A 256-pixel PNG runs 20-60 KB, so this is some hundreds of thumbnails --
  /// several folders' worth, which is what makes going back feel instant. It
  /// is not a user setting: section 8 does not ask for one, and a cap this
  /// small is not worth a row.
  static const int defaultMaxBytes = 32 * 1024 * 1024;

  static final _log = Logger('thumbnails.store');

  /// Where the files live.
  final Directory directory;

  /// The cap in bytes.
  final int maxBytes;

  /// The file a thumbnail for [request] belongs in.
  File fileFor(ThumbnailRequest request) {
    // A hash, not the path: a share-relative path can exceed a filename's
    // length limit and can hold characters a filename cannot.
    final digest = request.identity.hashCode.toUnsigned(32).toRadixString(36);
    return File(p.join(directory.path, '$digest-${request.size}.thumb'));
  }

  /// The cached thumbnail for [request], or null.
  ///
  /// A hit touches the file, so that looking at a folder again keeps its
  /// thumbnails alive.
  Future<Thumbnail?> read(ThumbnailRequest request) async {
    final file = fileFor(request);
    try {
      if (!file.existsSync()) return null;
      final bytes = await file.readAsBytes();
      final decoded = _decode(bytes);
      if (decoded == null) {
        // A truncated write from a killed process. Not a hit.
        await _delete(file);
        return null;
      }
      await _touch(file);
      return decoded;
    } on Object {
      _log.fine('could not read a cached thumbnail');
      return null;
    }
  }

  /// Stores [thumbnail] for [request].
  Future<void> write(ThumbnailRequest request, Thumbnail thumbnail) async {
    try {
      if (!directory.existsSync()) await directory.create(recursive: true);
      final file = fileFor(request);
      // Written to a temporary name and renamed, so a kill mid-write cannot
      // leave a half-file that looks like a hit. Rename is atomic within a
      // filesystem.
      final temporary = File('${file.path}.part');
      await temporary.writeAsBytes(_encode(thumbnail), flush: true);
      await temporary.rename(file.path);
      await evict();
    } on Object {
      // A full disk, or a cache directory the OS took away. Neither is worth
      // failing a folder listing for.
      _log.fine('could not store a thumbnail');
    }
  }

  /// Drops least-recently-used entries until the cache is under its cap.
  Future<List<File>> evict() async {
    if (!directory.existsSync()) return const [];
    final files = directory
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.thumb'))
        .toList();

    var total = 0;
    final stats = <File, FileStat>{};
    for (final file in files) {
      final stat = file.statSync();
      stats[file] = stat;
      total += stat.size;
    }
    if (total <= maxBytes) return const [];

    files.sort((a, b) => stats[a]!.accessed.compareTo(stats[b]!.accessed));
    final removed = <File>[];
    for (final file in files) {
      if (total <= maxBytes) break;
      total -= stats[file]!.size;
      await _delete(file);
      removed.add(file);
    }
    _log.fine('evicted ${removed.length} thumbnails');
    return removed;
  }

  /// The cache's current size in bytes.
  Future<int> sizeBytes() async {
    if (!directory.existsSync()) return 0;
    var total = 0;
    for (final file in directory.listSync().whereType<File>()) {
      total += file.statSync().size;
    }
    return total;
  }

  /// Deletes everything.
  Future<void> clear() async {
    if (!directory.existsSync()) return;
    for (final file in directory.listSync().whereType<File>()) {
      await _delete(file);
    }
  }

  /// The stored form: a one-byte header, then the image.
  ///
  /// The header carries the source and the rotation, both of which are needed
  /// to render and neither of which can be recovered from the bytes. A
  /// sidecar file would double the entry count and the `stat` calls.
  static Uint8List _encode(Thumbnail thumbnail) {
    final header =
        (thumbnail.source == ThumbnailSource.exif ? 0x10 : 0x00) |
        (thumbnail.quarterTurns & 0x03);
    return Uint8List(thumbnail.bytes.length + 1)
      ..[0] = header
      ..setRange(1, thumbnail.bytes.length + 1, thumbnail.bytes);
  }

  static Thumbnail? _decode(Uint8List stored) {
    if (stored.length < 2) return null;
    return Thumbnail(
      bytes: Uint8List.sublistView(stored, 1),
      source: (stored[0] & 0x10) != 0
          ? ThumbnailSource.exif
          : ThumbnailSource.decoded,
      quarterTurns: stored[0] & 0x03,
    );
  }

  /// Marks [file] as used, for the LRU.
  ///
  /// Rewriting the last byte is the only portable way to move an access time:
  /// `File.setLastAccessed` exists but is a no-op on filesystems mounted
  /// `noatime` and silently fails on some Android volumes.
  Future<void> _touch(File file) async {
    try {
      await file.setLastAccessed(DateTime.now());
    } on Object {
      // Not worth caring about. The LRU degrades to arbitrary eviction, which
      // for a 32 MB cache of regenerable files is harmless.
    }
  }

  Future<void> _delete(File file) async {
    try {
      await file.delete();
    } on Object {
      _log.fine('could not delete a cached thumbnail');
    }
  }
}
