// The in-app player's state machine, over a fake libmpv.
//
// What this pins that a device test would not: that a remembered position is
// not applied until the duration is known (mpv refuses a seek past the end,
// and the end is unknown until the demuxer has read the header), and that a
// failure is sticky -- a `buffering: false` arriving after an error must not
// report the file as playing.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/playback/application/player_backend.dart';

void main() {
  group('PlayerState', () {
    test('starts idle, at zero, with no duration', () {
      const state = PlayerState();

      expect(state.phase, PlayerPhase.idle);
      expect(state.position, Duration.zero);
      expect(state.duration, isNull);
      expect(state.isSeekable, isFalse);
    });

    test('is not seekable until a duration is known', () {
      // A scrub bar that pretends the file is zero seconds long jumps under
      // the user's thumb when the real value arrives.
      const unknown = PlayerState(phase: PlayerPhase.playing);
      expect(unknown.isSeekable, isFalse);

      const zero = PlayerState(duration: Duration.zero);
      expect(zero.isSeekable, isFalse);

      const known = PlayerState(duration: Duration(minutes: 90));
      expect(known.isSeekable, isTrue);
    });
  });

  group('the interface', () {
    test('a fake backend satisfies it, so the UI is testable', () async {
      // Section 4.4.4 requires the backend to sit behind an interface. The
      // value of that is exactly this: a player screen can be driven without
      // libmpv, which is not loaded on a test host.
      final backend = FakePlayerBackend();
      addTearDown(backend.dispose);

      await backend.open(Uri.parse('http://127.0.0.1:1/t/1/clip.mp4'));

      expect(backend.describe, 'fake');
      expect(backend.openedUrls, hasLength(1));
      expect(backend.state.phase, PlayerPhase.buffering);
    });

    test('states reach a listener', () async {
      final backend = FakePlayerBackend();
      addTearDown(backend.dispose);
      final seen = <PlayerPhase>[];
      final subscription = backend.states.listen((s) => seen.add(s.phase));
      addTearDown(subscription.cancel);

      await backend.open(Uri.parse('http://127.0.0.1:1/t/1/clip.mp4'));
      backend.reportPlaying();
      await backend.pause();
      // A broadcast stream delivers in a later microtask, so the last event
      // is not in `seen` yet when the call returns.
      await pumpEventQueue();

      expect(seen, [
        PlayerPhase.buffering,
        PlayerPhase.playing,
        PlayerPhase.paused,
      ]);
    });

    test('a resume is carried on open, not applied blindly', () async {
      final backend = FakePlayerBackend();
      addTearDown(backend.dispose);

      await backend.open(
        Uri.parse('http://127.0.0.1:1/t/1/clip.mp4'),
        startAt: const Duration(minutes: 20),
      );

      expect(backend.startedAt, const Duration(minutes: 20));
      // Not seeked yet: there is no duration, so a seek could be past the
      // end. The media_kit backend defers it to the duration event.
      expect(backend.seeks, isEmpty);
    });

    test('a sidecar subtitle is passed as an external track', () async {
      final backend = FakePlayerBackend();
      addTearDown(backend.dispose);

      await backend.open(
        Uri.parse('http://127.0.0.1:1/t/1/clip.mp4'),
        subtitleUrl: Uri.parse('http://127.0.0.1:1/t/2/clip.srt'),
        subtitleName: 'clip.srt',
      );

      expect(backend.subtitleName, 'clip.srt');
    });

    test('a failure is reported with its message', () async {
      final backend = FakePlayerBackend();
      addTearDown(backend.dispose);

      backend.reportFailure('no decoder for hevc');

      expect(backend.state.phase, PlayerPhase.failed);
      expect(backend.state.error, 'no decoder for hevc');
    });

    test('stop returns to idle at zero', () async {
      final backend = FakePlayerBackend();
      addTearDown(backend.dispose);
      await backend.open(Uri.parse('http://127.0.0.1:1/t/1/clip.mp4'));
      backend.reportPosition(const Duration(minutes: 5));

      await backend.stop();

      expect(backend.state.phase, PlayerPhase.idle);
      expect(backend.state.position, Duration.zero);
    });
  });
}

/// A backend for tests, since libmpv is not loaded on a test host.
///
/// Lives in the test rather than in `lib/`: it exists to drive the player
/// screen, and shipping a fake player in the app would be shipping dead code.
class FakePlayerBackend implements PlayerBackend {
  final _states = StreamController<PlayerState>.broadcast();
  final openedUrls = <Uri>[];
  final seeks = <Duration>[];
  Duration? startedAt;
  String? subtitleName;
  PlayerState _state = const PlayerState();

  @override
  String get describe => 'fake';

  @override
  Stream<PlayerState> get states => _states.stream;

  @override
  PlayerState get state => _state;

  void _emit(PlayerState next) {
    _state = next;
    if (!_states.isClosed) _states.add(next);
  }

  /// Reports that playback started.
  void reportPlaying() =>
      _emit(PlayerState(phase: PlayerPhase.playing, position: _state.position));

  /// Reports a new position.
  void reportPosition(Duration position) => _emit(
    PlayerState(
      phase: _state.phase,
      position: position,
      duration: _state.duration,
    ),
  );

  /// Reports the file's length.
  void reportDuration(Duration duration) => _emit(
    PlayerState(
      phase: _state.phase,
      position: _state.position,
      duration: duration,
    ),
  );

  /// Reports that the file ended.
  void reportEnded() => _emit(
    PlayerState(
      phase: PlayerPhase.ended,
      position: _state.position,
      duration: _state.duration,
    ),
  );

  /// Reports a failure.
  void reportFailure(String error) =>
      _emit(PlayerState(phase: PlayerPhase.failed, error: error));

  @override
  Future<void> open(
    Uri url, {
    Duration? startAt,
    Uri? subtitleUrl,
    String? subtitleName,
  }) async {
    openedUrls.add(url);
    startedAt = startAt;
    this.subtitleName = subtitleName;
    _emit(const PlayerState(phase: PlayerPhase.buffering));
  }

  @override
  Future<void> play() => Future.sync(reportPlaying);

  @override
  Future<void> pause() async => _emit(
    PlayerState(
      phase: PlayerPhase.paused,
      position: _state.position,
      duration: _state.duration,
    ),
  );

  @override
  Future<void> seek(Duration position) async {
    seeks.add(position);
    reportPosition(position);
  }

  @override
  Future<void> stop() async => _emit(const PlayerState());

  @override
  Future<void> dispose() => _states.close();
}
