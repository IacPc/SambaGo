/// Handing a published file to a player, per section 4.4.2.
library;

import 'dart:async';

import 'package:logging/logging.dart';
import 'package:samba_go/features/playback/domain/playback_target.dart';
import 'package:samba_go/platform/playback.g.dart';

/// How a launch went.
enum PlayerOutcome {
  /// A player took it.
  opened,

  /// No installed app would handle the intent.
  ///
  /// Section 4.4.2: offer the in-app player rather than failing.
  noPlayer,

  /// The platform has no external-player handoff at all (iOS, a test host).
  unsupported,
}

/// The result of a launch, and the position the player gave back.
final class PlayerResult {
  /// Creates a result.
  const new({required this.outcome, this.position});

  /// Whether a player took it.
  final PlayerOutcome outcome;

  /// Where the player stopped, when it reported one.
  ///
  /// Null when it reported nothing, which is most players. Not zero: "the
  /// player said nothing" and "the player said the start" lead to different
  /// decisions about whether to forget a remembered position.
  final Duration? position;

  /// Whether the in-app player should be offered instead.
  bool get needsFallback => outcome != PlayerOutcome.opened;
}

/// Hands a target to an external player.
///
/// Wraps the generated channel so that feature code and tests do not touch
/// Pigeon: on a test host the generated API throws on its first call, and
/// section 3.3's rule about platform code behind an interface applies here as
/// much as to the background host.
abstract interface class PlayerLauncher {
  /// Whether any installed app would play [mimeType].
  Future<bool> canPlay(String mimeType);

  /// Opens [target] in the user's default player.
  Future<PlayerResult> openDefault(PlaybackTarget target);

  /// Opens [target] through the system chooser.
  Future<PlayerResult> openWithChooser(PlaybackTarget target);
}

/// The Android launcher, over the Pigeon channel.
final class PlatformPlayerLauncher implements PlayerLauncher {
  /// Creates a launcher.
  new({PlayerHandoff? handoff}) : _handoff = handoff ?? PlayerHandoff();

  final PlayerHandoff _handoff;

  static final _log = Logger('playback.launcher');

  @override
  Future<bool> canPlay(String mimeType) async {
    try {
      return await _handoff.canOpen(mimeType);
    } on Object catch (e) {
      // Not an error worth showing: the pre-check is an optimisation, and a
      // launch that fails is handled by `needsFallback` anyway.
      _log.fine('could not pre-check a player: ${e.runtimeType}');
      return false;
    }
  }

  @override
  Future<PlayerResult> openDefault(PlaybackTarget target) =>
      _launch(target, _handoff.openInDefaultPlayer);

  @override
  Future<PlayerResult> openWithChooser(PlaybackTarget target) =>
      _launch(target, _handoff.openWithChooser);

  Future<PlayerResult> _launch(
    PlaybackTarget target,
    Future<PlaybackLaunch> Function(PlaybackRequest) open,
  ) async {
    final subtitle = target.primarySubtitle;
    try {
      final launch = await open(
        PlaybackRequest(
          url: target.url.toString(),
          mimeType: target.mimeType,
          title: target.name,
          subtitleUrl: subtitle?.url.toString(),
          subtitleName: subtitle?.name,
          positionMillis: target.resumeAtMillis,
        ),
      );
      return PlayerResult(
        outcome: launch.opened ? PlayerOutcome.opened : PlayerOutcome.noPlayer,
        position: launch.returnedPosition && launch.positionMillis != null
            ? Duration(milliseconds: launch.positionMillis!)
            : null,
      );
    } on Object catch (e) {
      // The channel itself failed, which on iOS and on a test host is what
      // "there is no handoff" looks like.
      _log.fine('the player handoff is unavailable: ${e.runtimeType}');
      return const PlayerResult(outcome: PlayerOutcome.unsupported);
    }
  }
}
