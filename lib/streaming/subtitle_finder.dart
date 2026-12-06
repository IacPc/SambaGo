/// Finds sidecar subtitle files next to a video.
///
/// Section 4.4.1: when a video is opened, look in the same folder for files
/// with the same basename and a subtitle extension, including language-tagged
/// variants such as `movie.it.srt` and `movie.eng.srt`, and register those on
/// the streaming server too.
library;

import 'package:meta/meta.dart';
import 'package:samba_go/core/mime_map.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_path.dart';

/// A subtitle file found beside a video.
@immutable
final class SubtitleMatch {
  /// Creates a match.
  const new({
    required this.entry,
    required this.language,
    required this.isExact,
  });

  /// The subtitle file.
  final SmbEntry entry;

  /// The language tag between the basename and the extension, if any.
  ///
  /// `movie.it.srt` yields `it`, `movie.srt` yields `null`. Kept as the
  /// server spelled it, so that `eng` is not rewritten to `en`: players show
  /// this string as the track's name.
  final String? language;

  /// Whether the name matched exactly, with no language tag.
  final bool isExact;

  /// The subtitle's MIME type.
  String get contentType => MimeMap.contentType(entry.name);

  @override
  String toString() =>
      'SubtitleMatch(${MimeMap.extensionOf(entry.name)}, '
      'language: $language)';
}

/// Matches subtitle sidecars to a video file.
abstract final class SubtitleFinder {
  /// How long a dotted segment may be and still be read as a language tag.
  ///
  /// Covers `it`, `eng`, `pt-BR` and `zh-Hans`, but not a segment of a name
  /// such as `movie.part2.srt`, which is not a language.
  static const maxLanguageTagLength = 7;

  /// The subtitles in [siblings] that belong to [videoName].
  ///
  /// Exact matches come first, then language-tagged ones in the order the
  /// listing gave them. Comparison is NFC/NFD-insensitive and
  /// case-insensitive, because a server may well hold `Movie.EN.SRT` beside
  /// `movie.mkv`.
  static List<SubtitleMatch> findFor(
    String videoName,
    Iterable<SmbEntry> siblings,
  ) {
    final stem = _stemOf(videoName);
    if (stem.isEmpty) return const [];
    final folded = _fold(stem);
    final exact = <SubtitleMatch>[];
    final tagged = <SubtitleMatch>[];

    for (final entry in siblings) {
      if (!entry.isFile) continue;
      if (!MimeMap.isSubtitle(entry.name)) continue;
      final subtitleStem = _stemOf(entry.name);
      final foldedStem = _fold(subtitleStem);

      if (foldedStem == folded) {
        exact.add(
          SubtitleMatch(entry: entry, language: null, isExact: true),
        );
        continue;
      }
      // `movie.it.srt`: the stem is `movie.it`, so strip one more segment.
      if (!foldedStem.startsWith('$folded.')) continue;
      final tag = subtitleStem.substring(stem.length + 1);
      if (tag.isEmpty || tag.length > maxLanguageTagLength) continue;
      if (tag.contains('.')) continue;
      tagged.add(
        SubtitleMatch(entry: entry, language: tag, isExact: false),
      );
    }
    return [...exact, ...tagged];
  }

  /// A filename without its final extension.
  static String _stemOf(String name) {
    final dot = name.lastIndexOf('.');
    if (dot <= 0) return name;
    return name.substring(0, dot);
  }

  /// Normalises for comparison: NFC, then lower case.
  static String _fold(String value) =>
      SmbPath.normalizeName(value).toLowerCase();
}
