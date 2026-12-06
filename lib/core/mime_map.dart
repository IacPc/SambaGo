/// The MIME map used by the loopback streaming server and the Android
/// `ACTION_VIEW` handoff.
///
/// Section 4.4.2 requires an *explicit* MIME type on the intent, because
/// `video/*` makes some players fall back to a generic decoder or refuse the
/// file outright. The map is therefore extension-driven and deliberately
/// hand-maintained rather than delegated to `package:mime`, whose table is
/// tuned for web content and lacks several container types that matter here
/// (`.ts`, `.m2ts`, `.flac` in older releases).
library;

/// What kind of content a remote file holds, as far as the UI cares.
enum MediaKind {
  /// Playable video; opens in an external player or the in-app player.
  video,

  /// Playable audio.
  audio,

  /// Viewable still image; downloaded then opened, per section 4.4.3.
  image,

  /// A sidecar subtitle track.
  subtitle,

  /// A document or archive: download then "Open with".
  other,
}

/// Maps filenames to MIME types and to a [MediaKind].
abstract final class MimeMap {
  /// The fallback for a video whose container is not in the table.
  ///
  /// Section 4.4.2: an unknown video extension is handed to the player as
  /// `video/*` rather than as a guess that might be wrong.
  static const genericVideo = 'video/*';

  /// The fallback for anything whose type cannot be determined at all.
  static const octetStream = 'application/octet-stream';

  static const Map<String, String> _video = {
    'mp4': 'video/mp4',
    'm4v': 'video/x-m4v',
    'mkv': 'video/x-matroska',
    'webm': 'video/webm',
    'mov': 'video/quicktime',
    'ts': 'video/mp2t',
    'm2ts': 'video/mp2t',
    'mts': 'video/mp2t',
    'avi': 'video/x-msvideo',
    'wmv': 'video/x-ms-wmv',
    'flv': 'video/x-flv',
    'mpg': 'video/mpeg',
    'mpeg': 'video/mpeg',
    '3gp': 'video/3gpp',
    'ogv': 'video/ogg',
  };

  static const Map<String, String> _audio = {
    'mp3': 'audio/mpeg',
    'flac': 'audio/flac',
    'wav': 'audio/wav',
    'm4a': 'audio/mp4',
    'aac': 'audio/aac',
    'ogg': 'audio/ogg',
    'oga': 'audio/ogg',
    'opus': 'audio/opus',
    'wma': 'audio/x-ms-wma',
    'alac': 'audio/alac',
    'aiff': 'audio/aiff',
    'ape': 'audio/x-ape',
  };

  static const Map<String, String> _image = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'gif': 'image/gif',
    'webp': 'image/webp',
    'bmp': 'image/bmp',
    'heic': 'image/heic',
    'heif': 'image/heif',
    'avif': 'image/avif',
    'tif': 'image/tiff',
    'tiff': 'image/tiff',
    'svg': 'image/svg+xml',
    'dng': 'image/x-adobe-dng',
  };

  static const Map<String, String> _subtitle = {
    'srt': 'application/x-subrip',
    'ass': 'text/x-ssa',
    'ssa': 'text/x-ssa',
    'vtt': 'text/vtt',
    'sub': 'application/x-subviewer',
    'idx': 'application/x-vobsub',
  };

  static const Map<String, String> _other = {
    'pdf': 'application/pdf',
    'txt': 'text/plain',
    'log': 'text/plain',
    'md': 'text/markdown',
    'json': 'application/json',
    'xml': 'application/xml',
    'csv': 'text/csv',
    'zip': 'application/zip',
    'rar': 'application/vnd.rar',
    '7z': 'application/x-7z-compressed',
    'tar': 'application/x-tar',
    'gz': 'application/gzip',
    'iso': 'application/x-iso9660-image',
    'epub': 'application/epub+zip',
    'doc': 'application/msword',
    'docx':
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls': 'application/vnd.ms-excel',
    'xlsx':
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'ppt': 'application/vnd.ms-powerpoint',
    'pptx':
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  };

  /// The subtitle extensions the sidecar finder looks for, lowercase.
  ///
  /// Section 4.4.1 names these exactly.
  static const Set<String> subtitleExtensions = {
    'srt',
    'ass',
    'ssa',
    'vtt',
    'sub',
    'idx',
  };

  /// The lowercase extension of [filename] without its dot, or `''`.
  ///
  /// A leading dot does not start an extension, so `.hidden` has none.
  static String extensionOf(String filename) {
    final slash = filename.lastIndexOf(RegExp(r'[/\\]'));
    final base = slash < 0 ? filename : filename.substring(slash + 1);
    final dot = base.lastIndexOf('.');
    if (dot <= 0 || dot == base.length - 1) return '';
    return base.substring(dot + 1).toLowerCase();
  }

  /// The [MediaKind] of [filename], from its extension.
  static MediaKind kindOf(String filename) {
    final ext = extensionOf(filename);
    if (_video.containsKey(ext)) return MediaKind.video;
    if (_audio.containsKey(ext)) return MediaKind.audio;
    if (_image.containsKey(ext)) return MediaKind.image;
    if (_subtitle.containsKey(ext)) return MediaKind.subtitle;
    return MediaKind.other;
  }

  /// The MIME type to put in an HTTP `Content-Type` header for [filename].
  ///
  /// Unlike [intentMimeType] this never answers `video/*`, which is not a
  /// valid `Content-Type`; an unknown extension becomes [octetStream].
  static String contentType(String filename) {
    final ext = extensionOf(filename);
    return _video[ext] ??
        _audio[ext] ??
        _image[ext] ??
        _subtitle[ext] ??
        _other[ext] ??
        octetStream;
  }

  /// The MIME type to put in an Android `ACTION_VIEW` intent for [filename].
  ///
  /// A video container we do not recognise becomes [genericVideo] so that
  /// video players still match the intent filter, per section 4.4.2.
  static String intentMimeType(String filename) {
    final ext = extensionOf(filename);
    final known = _video[ext] ?? _audio[ext] ?? _image[ext] ?? _other[ext];
    if (known != null) return known;
    return genericVideo;
  }

  /// Whether [filename] names a video container we can hand to a player.
  static bool isVideo(String filename) =>
      kindOf(filename) == MediaKind.video;

  /// Whether [filename] names a sidecar subtitle file.
  static bool isSubtitle(String filename) =>
      subtitleExtensions.contains(extensionOf(filename));
}
