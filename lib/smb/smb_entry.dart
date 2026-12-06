/// The metadata models returned by `SmbRepository`.
library;

import 'package:meta/meta.dart';
import 'package:samba_go/core/mime_map.dart';
import 'package:samba_go/smb/smb_path.dart';

/// What a directory entry is.
enum SmbEntryType {
  /// A regular file.
  file,

  /// A directory.
  directory,

  /// A symlink or reparse point. Followed for reads, never for recursion.
  link,

  /// Something the server reported that we do not model (device, pipe).
  other,
}

/// One entry in a directory listing, with the metadata the list UI needs.
///
/// A listing carries every entry's metadata, so the browser never issues a
/// request per row (section 3.4 and the 10,000-entry requirement in 4.2).
@immutable
final class SmbEntry {
  /// Creates a directory entry.
  const new({
    required this.name,
    required this.type,
    required this.size,
    required this.modified,
    this.created,
    this.isHidden = false,
    this.isReadOnly = false,
  });

  /// The entry's name within its parent, exactly as the server spelled it.
  ///
  /// Kept verbatim rather than normalised, because reading the file back
  /// requires the server's own spelling. Compare with [SmbPath.sameName].
  final String name;

  /// What kind of entry this is.
  final SmbEntryType type;

  /// Size in bytes. Meaningless for a directory, where it is 0.
  final int size;

  /// Last-modified time, used for cache keys, resume decisions and `ETag`.
  final DateTime modified;

  /// Creation time, when the server reports one.
  final DateTime? created;

  /// Whether the server marked the entry hidden, or its name starts with a dot.
  final bool isHidden;

  /// Whether the entry is read-only.
  final bool isReadOnly;

  /// Whether this entry is a directory.
  bool get isDirectory => type == SmbEntryType.directory;

  /// Whether this entry is a regular file.
  bool get isFile => type == SmbEntryType.file;

  /// What kind of content this entry holds, from its extension.
  MediaKind get mediaKind =>
      isDirectory ? MediaKind.other : MimeMap.kindOf(name);

  @override
  bool operator ==(Object other) =>
      other is SmbEntry &&
      SmbPath.sameName(other.name, name) &&
      other.type == type &&
      other.size == size &&
      other.modified == modified;

  @override
  int get hashCode =>
      Object.hash(SmbPath.normalizeName(name), type, size, modified);

  @override
  String toString() =>
      'SmbEntry(${Redacted.name(name)}, ${type.name}, $size B)';
}

/// Keeps entry names out of `toString()` output that might be logged.
abstract final class Redacted {
  /// Renders a name as its extension only.
  static String name(String value) => MimeMap.extensionOf(value).isEmpty
      ? '<entry>'
      : '<entry>.${MimeMap.extensionOf(value)}';
}

/// The result of `stat`, which is an entry plus the path it describes.
@immutable
final class SmbStat {
  /// Creates a stat result.
  const new({required this.path, required this.entry});

  /// The path that was stat'ed.
  final SmbPath path;

  /// The metadata the server returned.
  final SmbEntry entry;

  /// Size in bytes.
  int get size => entry.size;

  /// Last-modified time.
  DateTime get modified => entry.modified;

  /// Whether the path is a directory.
  bool get isDirectory => entry.isDirectory;

  @override
  String toString() => 'SmbStat(${path.display}, ${entry.size} B)';
}

/// What kind of share the server advertised.
enum SmbShareType {
  /// A disk share, the only kind this app can browse.
  disk,

  /// A printer share.
  printer,

  /// An IPC pipe share such as `IPC$`.
  ipc,

  /// Something else the server reported.
  other,
}

/// One share on a server, from share enumeration.
@immutable
final class SmbShare {
  /// Creates a share description.
  const new({
    required this.name,
    required this.type,
    this.comment,
  });

  /// The share's name, as used in a UNC path.
  final String name;

  /// What kind of share it is.
  final SmbShareType type;

  /// The server's description of the share, when it gave one.
  final String? comment;

  /// Whether this is an administrative share such as `C$` or `ADMIN$`.
  ///
  /// Section 4.2 hides these behind a toggle.
  bool get isAdministrative => name.endsWith(r'$');

  /// Whether this share can be browsed by this app.
  bool get isBrowsable => type == SmbShareType.disk;

  @override
  String toString() => 'SmbShare($name, ${type.name})';
}

/// How much space a share has, for the properties sheet.
@immutable
final class SmbShareSpace {
  /// Creates a space report.
  const new({required this.totalBytes, required this.freeBytes});

  /// The share's capacity in bytes.
  final int totalBytes;

  /// Free bytes available to this user.
  final int freeBytes;

  /// Bytes in use.
  int get usedBytes => totalBytes - freeBytes;

  @override
  String toString() => 'SmbShareSpace($freeBytes/$totalBytes free)';
}
