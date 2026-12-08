/// What identifies a thumbnail, and what came back.
library;

import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:samba_go/smb/smb_path.dart';

/// The identity of one thumbnail.
///
/// Section 4.2 keys the cache on "(server, path, size, mtime)". All four are
/// needed: the path alone collides across servers, and without size and mtime
/// a replaced file keeps its old picture for ever -- which is the bug users
/// notice, because the obvious way to fix a bad photo is to overwrite it.
@immutable
final class ThumbnailRequest {
  /// Creates a request.
  const new({
    required this.poolKey,
    required this.path,
    required this.size,
    required this.modified,
  });

  /// Which server and share, as the session pool names it.
  final String poolKey;

  /// The file, share-relative.
  final SmbPath path;

  /// Its size in bytes, part of the identity.
  final int size;

  /// Its modification time, part of the identity.
  final DateTime modified;

  /// A stable string identifying this exact version of this exact file.
  String get identity =>
      '$poolKey|${path.libraryPath}|$size|'
      '${modified.toUtc().millisecondsSinceEpoch}';

  @override
  bool operator ==(Object other) =>
      other is ThumbnailRequest && other.identity == identity;

  @override
  int get hashCode => identity.hashCode;
}

/// Where a thumbnail came from.
///
/// Carried through to the UI only for tests and diagnostics, but the
/// distinction is the whole design: [exif] costs 64 KiB and [decoded] costs
/// the file.
enum ThumbnailSource {
  /// The embedded EXIF thumbnail, from the head of the file.
  exif,

  /// The file was fetched whole and decoded down.
  decoded,
}

/// A thumbnail, ready to hand to `Image.memory`.
@immutable
final class Thumbnail {
  /// Creates a thumbnail.
  const new({
    required this.bytes,
    required this.source,
    required this.quarterTurns,
  });

  /// The encoded image.
  final Uint8List bytes;

  /// Where it came from.
  final ThumbnailSource source;

  /// Quarter-turns clockwise needed to show it upright.
  ///
  /// Zero for a [ThumbnailSource.decoded] thumbnail: that path decodes the
  /// original file, and Flutter's decoder applies the EXIF orientation tag
  /// itself. Only the extracted EXIF thumbnail needs turning, because it is a
  /// standalone JPEG with no tag of its own.
  final int quarterTurns;
}
