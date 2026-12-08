/// The brand palette, from `layout/Main-html` — the design reference.
///
/// Transcribed from the mockup's own markup rather than eyeballed from a
/// screenshot: every value here appears literally in `Main.dc.html`, and the
/// role comments are the design's own captions. The mockup is an icon and
/// colour reference, not a screen layout, so what it dictates is *which
/// colour means what* — and that is the part worth being exact about.
///
/// **These are fills, not ink.** The design presents each colour as a block
/// with a chosen text colour on top, and that is the only way most of them
/// clear WCAG AA. Measured against the light window (`#F7F4FA`):
///
/// | colour           | as a fill | as ink on light |
/// |------------------|-----------|-----------------|
/// | Noite violet     | 15.50     | 14.23           |
/// | Passista magenta |  4.72     |  4.34 ✗         |
/// | Fogo orange      |  5.42     |  3.03 ✗         |
/// | Ouro yellow      | 11.47     |  1.43 ✗         |
/// | Folha green      |  6.27     |  2.62 ✗         |
/// | Mar teal         |  5.37     |  3.06 ✗         |
/// | Alarme red       |  5.88     |  5.40           |
///
/// So a status is drawn as a filled chip or a bar with its paired `onFill`
/// over it, never as coloured text on the page. Ouro yellow as ink would be
/// 1.43:1, which is not a near miss — it is invisible.
/// `contrast_test.dart` asserts every pair below, so a later colour cannot
/// quietly fail.
library;

import 'package:material_ui/material_ui.dart';

/// The design's named colours, with the roles its captions give them.
abstract final class Palette {
  /// `#2E1A47`, PANTONE 2695 C. "Icon ground, sidebar, title bar."
  static const noiteViolet = Color(0xFF2E1A47);

  /// `#DA1884`, PANTONE 219 C. "Primary buttons, selection."
  static const passistaMagenta = Color(0xFFDA1884);

  /// `#FE5000`, PANTONE Orange 021 C. "Queued or paused transfers."
  static const fogoOrange = Color(0xFFFE5000);

  /// `#FFC72C`, PANTONE 123 C. "Warnings, favourites."
  static const ouroYellow = Color(0xFFFFC72C);

  /// `#00B140`, PANTONE 354 C. "Connected, transfer complete."
  static const folhaGreen = Color(0xFF00B140);

  /// `#009CA6`, PANTONE 320 C. "Progress bars, active transfer."
  static const marTeal = Color(0xFF009CA6);

  /// `#C8102E`, PANTONE 186 C. "Errors, access denied, delete."
  static const alarmeRed = Color(0xFFC8102E);

  /// `#101820`, PANTONE Black 6 C. "Body text on light surfaces."
  static const surdoBlack = Color(0xFF101820);

  /// `#F7F4FA`. The light window's background.
  static const lightWindow = Color(0xFFF7F4FA);

  /// `#1A0F2B`. The dark window's background.
  static const darkWindow = Color(0xFF1A0F2B);

  /// `#FFF4E0`. The icon figure's plume; a warm surface tint.
  static const plumeCream = Color(0xFFFFF4E0);

  /// `#FFFFFF`. The card surface every swatch in the mockup sits on.
  static const card = Color(0xFFFFFFFF);

  /// `#DDD5E6`. The 1 px border around every card in the mockup.
  static const cardBorder = Color(0xFFDDD5E6);

  /// `#594B6B`. The mockup's secondary text, 7.29:1 on [lightWindow].
  static const mutedInk = Color(0xFF594B6B);

  /// 14 px, the radius on every card in the mockup.
  static const cardRadius = 14.0;

  /// Passista magenta darkened until it is legible as text on light.
  ///
  /// The brand magenta is 4.34:1 on [lightWindow] and 4.72:1 on [card]: good
  /// enough to *fill* a button with white on top, not good enough to be a
  /// text button's label or a link. Same hue and saturation, lightness 0.47 →
  /// 0.43, which reaches 5.01:1 on the window and 5.46:1 on a card.
  ///
  /// Two values rather than one because a single magenta cannot clear AA at
  /// both ends: anything dark enough for the light window is darker than the
  /// dark window itself.
  static const magentaInkOnLight = Color(0xFFC81679);

  /// Passista magenta lightened until it is legible as text on dark.
  ///
  /// 3.87:1 unmodified on [darkWindow]; lightness 0.47 → 0.57 gives 4.87:1.
  /// The intermediate 0.53 (`#E72993`) measures 4.48:1 and was rejected for
  /// missing AA by 0.02 — close enough to look fine and still fail.
  static const magentaInkOnDark = Color(0xFFE93C9C);
}
