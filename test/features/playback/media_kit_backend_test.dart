// QD-16: a permanent "Buffering..." label over a video that is playing.
//
// `player_backend_test.dart` drives a hand-written fake backend, which cannot
// see this: the bug is in `MediaKitPlayerBackend`'s own listener. This builds
// the real backend over a real `Player` whose platform side is the only fake
// (libmpv is not loadable on a test host), so the code under test is the
// backend's translation of libmpv's events into a phase.
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:samba_go/features/playback/application/player_backend.dart';

/// A libmpv stand-in the test feeds events to, exactly as mpv would emit them.
class _FakePlatform extends PlatformPlayer {
  new() : super(configuration: const PlayerConfiguration());

  void playing(bool value) {
    state = state.copyWith(playing: value);
    playingController.add(value);
  }

  void buffering(bool value) {
    state = state.copyWith(buffering: value);
    bufferingController.add(value);
  }

  void fail(String message) => errorController.add(message);

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

void main() {
  late _FakePlatform platform;
  late MediaKitPlayerBackend backend;

  setUp(() {
    platform = _FakePlatform();
    backend = MediaKitPlayerBackend(player: Player(platformPlayer: platform));
  });

  tearDown(() => backend.dispose());

  Future<PlayerPhase> phaseAfter(void Function() events) async {
    events();
    await pumpEventQueue();
    return backend.state.phase;
  }

  test('buffering is shown while mpv is buffering', () async {
    expect(
      await phaseAfter(() {
        platform
          ..playing(true)
          ..buffering(true);
      }),
      PlayerPhase.buffering,
    );
  });

  test('and cleared when mpv stops buffering, back to playing', () async {
    final phase = await phaseAfter(() {
      platform
        ..playing(true)
        ..buffering(true)
        ..buffering(false);
    });

    expect(phase, PlayerPhase.playing);
  });

  test('a stall mid-playback shows and then clears', () async {
    expect(
      await phaseAfter(() {
        platform
          ..playing(true)
          ..buffering(false);
      }),
      PlayerPhase.playing,
    );
    expect(
      await phaseAfter(() => platform.buffering(true)),
      PlayerPhase.buffering,
    );
    expect(
      await phaseAfter(() => platform.buffering(false)),
      PlayerPhase.playing,
    );
  });

  test('buffering that ends while paused returns to paused', () async {
    final phase = await phaseAfter(() {
      platform
        ..playing(false)
        ..buffering(true)
        ..buffering(false);
    });

    expect(phase, PlayerPhase.paused);
  });

  test('a failure stays failed when buffering ends after it', () async {
    platform.buffering(true);
    await pumpEventQueue();
    platform.fail('boom');
    await pumpEventQueue();
    expect(backend.state.phase, PlayerPhase.failed);

    platform.buffering(false);
    await pumpEventQueue();

    expect(backend.state.phase, PlayerPhase.failed);
  });
}
