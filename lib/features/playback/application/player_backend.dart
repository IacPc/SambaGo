/// The in-app player, behind the interface section 4.4.4 asks for.
library;

import 'dart:async';

import 'package:logging/logging.dart';
import 'package:media_kit/media_kit.dart';
import 'package:meta/meta.dart';

/// What the player is doing.
enum PlayerPhase {
  /// Nothing is loaded.
  idle,

  /// Loading, or waiting for bytes.
  buffering,

  /// Running.
  playing,

  /// Loaded and stopped.
  paused,

  /// Reached the end.
  ended,

  /// Could not play it.
  failed,
}

/// A snapshot of the player, for the UI to render.
@immutable
final class PlayerState {
  /// Creates a state.
  const new({
    this.phase = PlayerPhase.idle,
    this.position = Duration.zero,
    this.duration,
    this.error,
  });

  /// What the player is doing.
  final PlayerPhase phase;

  /// Where it is.
  final Duration position;

  /// How long the file is, once known.
  ///
  /// Null until the demuxer has read enough. A seek bar must handle that: a
  /// file served over SMB can take a moment to report one, and a bar that
  /// assumes zero jumps when the real value arrives.
  final Duration? duration;

  /// Why it failed, when it did.
  final String? error;

  /// Whether the user can scrub.
  bool get isSeekable => duration != null && duration! > Duration.zero;
}

/// Plays a proxy URL inside the app.
///
/// Section 4.4.4 requires this to sit behind an interface, which is what makes
/// the backend replaceable: `media_kit` was chosen after measuring that its
/// `libmpv.so` is 16 KB-aligned and that its bundled ffmpeg reports
/// `--disable-gpl --enable-version3`, but neither fact is permanent, and
/// `video_player` is the documented alternative.
abstract interface class PlayerBackend {
  /// A short name for diagnostics.
  String get describe;

  /// The player's state as it changes.
  Stream<PlayerState> get states;

  /// The last state seen, so a new listener does not start blank.
  PlayerState get state;

  /// Loads [url] and starts playing.
  ///
  /// [startAt] resumes from a remembered position (section 4.4.2).
  /// [subtitleUrl] is loaded as an external track, which is what the sidecars
  /// published by the proxy are for.
  Future<void> open(
    Uri url, {
    Duration? startAt,
    Uri? subtitleUrl,
    String? subtitleName,
  });

  /// Resumes.
  Future<void> play();

  /// Pauses.
  Future<void> pause();

  /// Jumps to [position].
  Future<void> seek(Duration position);

  /// Stops and unloads.
  Future<void> stop();

  /// Releases the backend. Not reusable afterwards.
  Future<void> dispose();
}

/// The `media_kit` backend: libmpv, so MKV, HEVC, AC-3 and DTS all play.
///
/// Chosen over `video_player` because section 4.4.4 names it first and
/// because ExoPlayer's codec support varies by device while libmpv's does
/// not. The three checks that section demands before adopting it were made
/// rather than assumed; see ADR 0017.
final class MediaKitPlayerBackend implements PlayerBackend {
  /// Creates a backend.
  ///
  /// [player] is injected for tests, which cannot start libmpv: the native
  /// library is not loaded on a test host.
  new({Player? player}) : _player = player ?? Player() {
    _listen();
  }

  final Player _player;

  /// The libmpv player, for the video surface.
  ///
  /// Exposed because `media_kit_video`'s `VideoController` needs the concrete
  /// `Player`, and putting a Flutter widget or a controller on
  /// [PlayerBackend] would drag `media_kit` into every implementation of it --
  /// which is the opposite of what section 4.4.4's interface is for. The
  /// player screen reaches for this behind an `is` check.
  Player get player => _player;

  final _states = StreamController<PlayerState>.broadcast();
  final _subscriptions = <StreamSubscription<Object?>>[];

  static final _log = Logger('playback.backend.media_kit');

  PlayerState _state = const PlayerState();
  Duration? _pendingSeek;

  @override
  String get describe => 'media_kit';

  @override
  Stream<PlayerState> get states => _states.stream;

  @override
  PlayerState get state => _state;

  void _listen() {
    final stream = _player.stream;
    _subscriptions.addAll([
      stream.playing.listen((playing) {
        if (_state.phase == PlayerPhase.failed) return;
        _emit(phase: playing ? PlayerPhase.playing : PlayerPhase.paused);
      }),
      stream.buffering.listen((buffering) {
        if (_state.phase == PlayerPhase.failed) return;
        if (buffering) {
          _emit(phase: PlayerPhase.buffering);
        } else if (_state.phase == PlayerPhase.buffering) {
          // The other half of the event. This used to ignore `false`, so the
          // first buffering state -- set by `open` -- was never left, and the
          // "Buffering..." label sat over a video that was playing (QD-16).
          // libmpv does not repeat `playing`, so the phase it returns to is
          // read from the player rather than waited for.
          _emit(
            phase: _player.state.playing
                ? PlayerPhase.playing
                : PlayerPhase.paused,
          );
        }
      }),
      stream.position.listen((position) => _emit(position: position)),
      stream.duration.listen((duration) {
        _emit(duration: duration > Duration.zero ? duration : null);
        // A resume cannot be applied before the duration is known: mpv
        // rejects a seek past the end, and the end is unknown until the
        // demuxer has read the header.
        final pending = _pendingSeek;
        if (pending != null && duration > pending) {
          _pendingSeek = null;
          unawaited(seek(pending));
        }
      }),
      stream.completed.listen((completed) {
        if (completed) _emit(phase: PlayerPhase.ended);
      }),
      stream.error.listen((error) {
        // The message, not the URL: it carries the proxy token, and section
        // 4.4.1 says never to log that.
        _log.warning('the in-app player failed');
        _emit(phase: PlayerPhase.failed, error: error);
      }),
    ]);
  }

  void _emit({
    PlayerPhase? phase,
    Duration? position,
    Duration? duration,
    String? error,
  }) {
    _state = PlayerState(
      phase: phase ?? _state.phase,
      position: position ?? _state.position,
      duration: duration ?? _state.duration,
      error: error ?? _state.error,
    );
    if (!_states.isClosed) _states.add(_state);
  }

  @override
  Future<void> open(
    Uri url, {
    Duration? startAt,
    Uri? subtitleUrl,
    String? subtitleName,
  }) async {
    _state = const PlayerState(phase: PlayerPhase.buffering);
    _pendingSeek = startAt;
    await _player.open(Media(url.toString()));
    if (subtitleUrl != null) {
      await _player.setSubtitleTrack(
        SubtitleTrack.uri(subtitleUrl.toString(), title: subtitleName),
      );
    }
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> stop() async {
    _pendingSeek = null;
    await _player.stop();
    _emit(phase: PlayerPhase.idle, position: Duration.zero);
  }

  @override
  Future<void> dispose() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _states.close();
    await _player.dispose();
  }
}
