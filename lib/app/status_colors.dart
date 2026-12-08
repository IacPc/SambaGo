/// The design's status colours, as a theme extension.
///
/// `ColorScheme` has slots for primary, error and a dozen surface tones; it
/// has none for "queued", "running" or "connected". The design assigns a
/// colour to each of those by name — "Queued or paused transfers", "Progress
/// bars, active transfer", "Connected, transfer complete" — so they need
/// somewhere to live that is not a `Color` constant reached for at a call
/// site.
///
/// **Fixed, not dynamic.** The app honours the platform's dynamic palette for
/// the Material scheme (section 8 asks for "Material 3, dynamic colour"), and
/// these deliberately do not follow it. A wallpaper that turned "transfer
/// complete" and "access denied" into two shades of the same blue would take
/// meaning away from the one part of the UI where colour *is* the meaning.
/// Chrome follows the wallpaper; status does not.
library;

import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/palette.dart';

/// A status colour and the only ink that is legible on it.
///
/// Paired because the two are not independent: every one of these fills fails
/// AA against at least one of black and white, so a call site that picked the
/// fill and left the foreground to Material would sometimes be unreadable.
@immutable
final class StatusColor {
  /// Creates a status colour.
  const new({required this.fill, required this.onFill});

  /// The block, chip or bar.
  final Color fill;

  /// Text and icons drawn on [fill].
  final Color onFill;
}

/// Where each transfer and connection state takes its colour from.
@immutable
final class StatusColors extends ThemeExtension<StatusColors> {
  /// Creates the set.
  const new({
    required this.queued,
    required this.running,
    required this.complete,
    required this.warning,
    required this.failed,
  });

  /// The design's assignments, for both themes.
  ///
  /// One set rather than a light and a dark one: each fill carries its own
  /// [StatusColor.onFill], so the pair is legible on either window without
  /// being restated. Measured in `contrast_test.dart`.
  static const brand = StatusColors(
    // "Queued or paused transfers."
    queued: StatusColor(fill: Palette.fogoOrange, onFill: Palette.surdoBlack),
    // "Progress bars, active transfer."
    running: StatusColor(fill: Palette.marTeal, onFill: Palette.surdoBlack),
    // "Connected, transfer complete."
    complete: StatusColor(fill: Palette.folhaGreen, onFill: Palette.surdoBlack),
    // "Warnings, favourites."
    warning: StatusColor(fill: Palette.ouroYellow, onFill: Palette.surdoBlack),
    // "Errors, access denied, delete." The same red the `ColorScheme` uses
    // for `error`, named here too so a status row does not have to reach
    // across to the scheme for one of its five cases.
    failed: StatusColor(fill: Palette.alarmeRed, onFill: Palette.card),
  );

  /// Waiting for a slot, or paused by the user.
  final StatusColor queued;

  /// Moving bytes now. Also the progress bar's own colour.
  final StatusColor running;

  /// Finished, and a connected server.
  final StatusColor complete;

  /// Something the user should look at but that has not failed.
  final StatusColor warning;

  /// Failed, refused or denied.
  final StatusColor failed;

  /// The set in force, or [brand] when a theme forgot to carry one.
  ///
  /// Falling back rather than throwing: a missing extension should not be able
  /// to take a screen down, and every theme this app builds installs one.
  static StatusColors of(BuildContext context) =>
      Theme.of(context).extension<StatusColors>() ?? brand;

  @override
  StatusColors copyWith({
    StatusColor? queued,
    StatusColor? running,
    StatusColor? complete,
    StatusColor? warning,
    StatusColor? failed,
  }) => StatusColors(
    queued: queued ?? this.queued,
    running: running ?? this.running,
    complete: complete ?? this.complete,
    warning: warning ?? this.warning,
    failed: failed ?? this.failed,
  );

  /// Unchanged across a theme animation.
  ///
  /// Interpolating these would put the colours *between* two meanings on
  /// screen for the length of the transition — a transfer that is briefly
  /// half "failed" and half "complete". They snap instead, which for a
  /// semantic colour is the honest behaviour.
  @override
  StatusColors lerp(StatusColors? other, double t) =>
      t < 0.5 ? this : (other ?? this);
}
