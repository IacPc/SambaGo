/// Publishes a file on the loopback proxy and keeps the proxy alive.
library;

import 'dart:async';

import 'package:logging/logging.dart';
import 'package:samba_go/core/mime_map.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/playback/application/resume_positions.dart';
import 'package:samba_go/features/playback/application/streaming_host.dart';
import 'package:samba_go/features/playback/domain/playback_target.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';
import 'package:samba_go/streaming/local_media_server.dart';
import 'package:samba_go/streaming/subtitle_finder.dart';

/// The proxy would not start.
final class StreamingUnavailableFailure extends Failure {
  /// Creates the failure.
  const new({required super.message, super.technicalDetail})
    : super(isRetryable: true);
}

/// Owns the proxy's lifetime and what is published on it.
///
/// One of these per app, held alive by its provider. It exists because three
/// things have to happen in a fixed order and no single piece of section 4.4
/// owns all three:
///
///  1. the proxy starts, so there is a port and a fresh token;
///  2. the foreground service starts **while the app is still foreground**,
///     because section 6.2 forbids a background start;
///  3. only then is the player launched, which immediately backgrounds us.
///
/// Getting (2) and (3) the wrong way round is not a slow failure: the start
/// throws `ForegroundServiceStartNotAllowedException`, the process is frozen
/// about ten seconds later, and playback stops with no error anywhere.
final class StreamingSession {
  /// Creates a session.
  new({
    required this.host,
    required this.resumePositions,
    LocalMediaServer? proxy,
  }) : proxy = proxy ?? LocalMediaServer() {
    this.proxy.onIdleStop = () => unawaited(host.stop());
  }

  /// The loopback HTTP server from section 4.4.1.
  final LocalMediaServer proxy;

  /// What keeps this process alive while a player reads.
  final StreamingHost host;

  /// Where the user stopped last time.
  final ResumePositions resumePositions;

  static final _log = Logger('playback.session');

  /// What is being watched right now, for the notification and for `stop`.
  PlaybackTarget? _current;

  /// The file currently published, or null when nothing is.
  PlaybackTarget? get current => _current;

  /// Whether the proxy is listening.
  bool get isRunning => proxy.isRunning;

  /// Publishes [entry] and everything a player needs to play it.
  ///
  /// [siblings] is the folder's listing, used to find sidecar subtitles
  /// (section 4.4.1). Pass an empty list to skip the search.
  ///
  /// The service is started before this returns, so the caller may launch a
  /// player immediately. When the platform refuses the service this still
  /// succeeds: the proxy works for as long as the app is foreground, which is
  /// exactly what the in-app player needs.
  Future<Result<PlaybackTarget>> publish({
    required String serverId,
    required String share,
    required SmbEntry entry,
    required SmbPath path,
    required SmbRepository repository,
    required String poolKey,
    required StreamingNotificationText text,
    Iterable<SmbEntry> siblings = const [],
  }) async {
    try {
      if (!proxy.isRunning) await proxy.start();
    } on Object catch (e) {
      // A loopback bind failing is unusual and not the user's fault, so it
      // gets its own failure rather than being folded into an SMB one.
      _log.warning('the loopback proxy would not bind: ${e.runtimeType}');
      return Err(
        StreamingUnavailableFailure(
          message: 'The local media server could not start.',
          technicalDetail: e.runtimeType.toString(),
        ),
      );
    }

    final url = proxy.publish(
      path: path,
      size: entry.size,
      modified: entry.modified,
      repository: repository,
      poolKey: poolKey,
    );

    final subtitles = <PublishedSubtitle>[];
    // Null at the share's root, where `parent` has nowhere to go. A video
    // there still plays; it just has no folder to search for sidecars.
    final folder = path.parent;
    for (final match
        in folder == null
            ? const <SubtitleMatch>[]
            : SubtitleFinder.findFor(entry.name, siblings)) {
      final child = folder!.child(match.entry.name);
      if (child case Ok<SmbPath>(value: final subtitlePath)) {
        subtitles.add(
          PublishedSubtitle(
            url: proxy.publish(
              path: subtitlePath,
              size: match.entry.size,
              modified: match.entry.modified,
              repository: repository,
              poolKey: poolKey,
            ),
            name: match.entry.name,
            language: match.language,
          ),
        );
      }
    }

    final resume = await resumePositions.read(
      serverId: serverId,
      share: share,
      path: path.libraryPath,
    );

    final target = PlaybackTarget(
      url: url,
      entry: entry,
      mimeType: MimeMap.intentMimeType(entry.name),
      subtitles: subtitles,
      resumeAtMillis: resume?.inMilliseconds,
    );
    _current = target;

    // Started here, not by the caller, so the ordering above cannot be got
    // wrong by a new call site. The wording is passed in for the same reason
    // `TransfersCoordinator.ensureRunning` takes it: this isolate has no
    // `BuildContext`, and section 8 requires every string to come from the
    // ARB files.
    await host.start(text, body: entry.name);
    return Ok(target);
  }

  /// Runs [play], keeping the proxy up for as long as it takes.
  ///
  /// [play] completes when the player closes, however long it sat paused
  /// before that.
  Future<T> whilePlaying<T>(Future<T> Function() play) async {
    final release = proxy.hold();
    try {
      return await play();
    } finally {
      release();
    }
  }

  /// Updates the notification to name [target], without republishing.
  Future<void> nowPlaying(
    PlaybackTarget target,
    StreamingNotificationText text,
  ) async {
    _current = target;
    await host.update(title: text.title, body: target.name);
  }

  /// Remembers where a player stopped.
  ///
  /// [duration] lets a position at the very end be treated as "finished"
  /// rather than resumed; most players do not report one.
  Future<void> remember({
    required String serverId,
    required String share,
    required SmbPath path,
    required Duration position,
    Duration? duration,
  }) => resumePositions.write(
    serverId: serverId,
    share: share,
    path: path.libraryPath,
    position: position,
    duration: duration,
  );

  /// Stops the proxy and the service, and forgets what was published.
  ///
  /// Tokens are rotated on the next start, so the URLs a player still holds
  /// stop working -- which is the point of rotating them (section 4.4.1).
  Future<void> stop() async {
    _current = null;
    proxy.registry.clear();
    await proxy.stop();
    await host.stop();
  }

  /// Releases everything. Does not wait for a player to finish.
  Future<void> dispose() async {
    await stop();
    await host.dispose();
  }
}
