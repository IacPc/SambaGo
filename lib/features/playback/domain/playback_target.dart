/// What is about to be played, and the URLs a player needs for it.
library;

import 'package:meta/meta.dart';
import 'package:samba_go/smb/smb_entry.dart';

/// A subtitle track published alongside a video.
@immutable
final class PublishedSubtitle {
  /// Creates a published track.
  const new({required this.url, required this.name, required this.language});

  /// The proxy URL the player fetches the track from.
  final Uri url;

  /// The sidecar's filename, which players show as the track's name.
  final String name;

  /// The language tag the name carried, as the server spelled it.
  ///
  /// Null when the sidecar had no tag. Not normalised: a player showing `eng`
  /// is showing what is on the share, which is less confusing than showing
  /// `en` for a file called `movie.eng.srt`.
  final String? language;
}

/// A file published on the proxy, ready to hand to a player.
@immutable
final class PlaybackTarget {
  /// Creates a target.
  const new({
    required this.url,
    required this.entry,
    required this.mimeType,
    this.subtitles = const [],
    this.resumeAtMillis,
  });

  /// The proxy URL. Loopback and token-bearing; never an `smb://` URL.
  final Uri url;

  /// The listing entry this came from.
  final SmbEntry entry;

  /// The explicit MIME type to put on the intent.
  final String mimeType;

  /// Sidecar subtitles found in the same folder, best match first.
  final List<PublishedSubtitle> subtitles;

  /// Where a previous session stopped, in milliseconds.
  final int? resumeAtMillis;

  /// The track a player should be pointed at, or null when there is none.
  ///
  /// The first match, which `SubtitleFinder` has already ordered so that an
  /// exact name beats a language-tagged one. Players take one sidecar URL on
  /// the intent; the rest are published and reachable, but a player has no
  /// way to be told about them.
  PublishedSubtitle? get primarySubtitle =>
      subtitles.isEmpty ? null : subtitles.first;

  /// The file's name.
  String get name => entry.name;
}
