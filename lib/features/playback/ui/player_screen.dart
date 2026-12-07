/// Section 4.4.4's in-app player.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:samba_go/core/formatters.dart';
import 'package:samba_go/features/playback/application/player_backend.dart';
import 'package:samba_go/features/playback/domain/playback_target.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

/// Plays a published file inside the app.
///
/// Section 4.4.4: "Plays the same proxy URL, loads sidecar subtitles as
/// external tracks, remembers the position." The URL is the one the external
/// handoff would have used, so nothing about the proxy changes between the
/// two paths -- which is why the same sidecars work in both.
///
/// Pushed with [Navigator.push] rather than registered as a route, for the
/// same reason as the image viewer: the target is a live object holding a
/// token that is rotated on every proxy start, so a cold launch of its URL
/// could never resolve.
class PlayerScreen extends StatefulWidget {
  /// Creates the player.
  const new({
    required this.target,
    required this.backend,
    this.onProgress,
    super.key,
  });

  /// What to play.
  final PlaybackTarget target;

  /// The backend. Injected so a test can drive it without libmpv.
  final PlayerBackend backend;

  /// Called as the position moves, so the caller can remember it.
  ///
  /// Called on exit too, which is when it matters: section 4.4.2 wants the
  /// position persisted per file.
  final void Function(Duration position, Duration? duration)? onProgress;

  /// Opens the player and returns where it stopped.
  static Future<Duration?> push(
    BuildContext context, {
    required PlaybackTarget target,
    required PlayerBackend backend,
    void Function(Duration, Duration?)? onProgress,
  }) => Navigator.of(context).push<Duration>(
    MaterialPageRoute(
      builder: (context) => PlayerScreen(
        target: target,
        backend: backend,
        onProgress: onProgress,
      ),
    ),
  );

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  VideoController? _video;
  StreamSubscription<PlayerState>? _subscription;
  PlayerState _state = const PlayerState();
  var _chromeVisible = true;

  @override
  void initState() {
    super.initState();
    _subscription = widget.backend.states.listen((state) {
      if (mounted) setState(() => _state = state);
      widget.onProgress?.call(state.position, state.duration);
    });
    unawaited(_start());
  }

  Future<void> _start() async {
    final backend = widget.backend;
    // The video surface only exists for the media_kit backend. Asking it for
    // one through a cast rather than putting a Flutter widget on the
    // interface: section 4.4.4 wants the *backend* behind an interface, and a
    // widget-typed member would drag media_kit into every implementation.
    if (backend is MediaKitPlayerBackend) {
      _video = VideoController(backend.player);
    }
    final subtitle = widget.target.primarySubtitle;
    await backend.open(
      widget.target.url,
      startAt: widget.target.resumeAtMillis == null
          ? null
          : Duration(milliseconds: widget.target.resumeAtMillis!),
      subtitleUrl: subtitle?.url,
      subtitleName: subtitle?.name,
    );
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    // Stopped, not disposed: the backend belongs to whoever built it, and the
    // same instance is reused for the next file.
    unawaited(widget.backend.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final video = _video;

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) widget.onProgress?.call(_state.position, _state.duration);
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        extendBodyBehindAppBar: true,
        appBar: _chromeVisible
            ? AppBar(
                backgroundColor: Colors.black54,
                foregroundColor: Colors.white,
                title: Text(
                  widget.target.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              )
            : null,
        body: GestureDetector(
          onTap: () => setState(() => _chromeVisible = !_chromeVisible),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (video != null)
                // `controls: null` is media_kit's own "no controls": the
                // package's NoVideoControls constant *is* null, and passing
                // it loses the parameter's type.
                Video(controller: video, controls: null)
              else
                const ColoredBox(color: Colors.black),
              if (_state.phase == PlayerPhase.failed)
                const _Failed()
              else if (_state.phase == PlayerPhase.buffering)
                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text(
                        l10n.playerBuffering,
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              if (_chromeVisible && _state.phase != PlayerPhase.failed)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: _Controls(
                    state: _state,
                    backend: widget.backend,
                    subtitle: widget.target.primarySubtitle?.name,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Play, pause, scrub and the times.
class _Controls extends StatelessWidget {
  const new({
    required this.state,
    required this.backend,
    required this.subtitle,
  });

  final PlayerState state;
  final PlayerBackend backend;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final duration = state.duration;
    final playing = state.phase == PlayerPhase.playing;

    return ColoredBox(
      color: Colors.black54,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Slider(
                // Disabled until the duration is known: a scrub bar that
                // pretends the file is zero seconds long jumps under the
                // user's thumb when the real value arrives.
                value: state.isSeekable
                    ? state.position.inMilliseconds
                          .clamp(0, duration!.inMilliseconds)
                          .toDouble()
                    : 0,
                max: state.isSeekable ? duration!.inMilliseconds.toDouble() : 1,
                onChanged: state.isSeekable
                    ? (value) => unawaited(
                        backend.seek(Duration(milliseconds: value.round())),
                      )
                    : null,
              ),
              Row(
                children: [
                  IconButton(
                    onPressed: () => unawaited(switch (state.phase) {
                      PlayerPhase.ended => backend.seek(Duration.zero),
                      _ when playing => backend.pause(),
                      _ => backend.play(),
                    }),
                    icon: Icon(switch (state.phase) {
                      PlayerPhase.ended => Icons.replay,
                      _ when playing => Icons.pause,
                      _ => Icons.play_arrow,
                    }, color: Colors.white),
                    tooltip: switch (state.phase) {
                      PlayerPhase.ended => l10n.playerReplay,
                      _ when playing => l10n.playerPause,
                      _ => l10n.playerPlay,
                    },
                  ),
                  Text(
                    Formatters.shortDuration(state.position),
                    style: const TextStyle(color: Colors.white),
                  ),
                  if (duration != null)
                    Text(
                      ' / ${Formatters.shortDuration(duration)}',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  const Spacer(),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Tooltip(
                        message: l10n.playbackSubtitleTrack(subtitle!),
                        child: const Icon(
                          Icons.subtitles,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Says the file would not play, without saying what libmpv said about it.
///
/// `PlayerState.error` is deliberately not shown: it is libmpv's own message
/// and routinely contains the proxy URL, which carries the session token.
/// Section 5 forbids that on screen as firmly as in a log. It is logged
/// redacted by the backend, which is where a diagnosis belongs.
class _Failed extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.white54),
            const SizedBox(height: 16),
            Text(
              l10n.playerFailed,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 8),
            // Section 4.4.3: "A file the device cannot decode will not play,
            // and the app says so rather than pretending otherwise."
            Text(
              l10n.playerFailedBody,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }
}
