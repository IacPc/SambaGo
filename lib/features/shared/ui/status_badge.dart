/// A status, drawn the way the design's palette allows.
library;

import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/status_colors.dart';

/// An icon on a filled disc of its status colour.
///
/// The design presents every status colour as a block with a chosen ink on
/// top, and for most of them that is the only legible form: Fogo orange as a
/// bare glyph on the light window is 3.03:1 and Folha green 2.62:1, while the
/// same colours *behind* Surdo black clear AA at 5.42 and 6.27. So a status is
/// a disc, not a tinted glyph.
///
/// Shared rather than written twice, because the two places that need it --
/// a queue row and the guest-connection warning -- would otherwise drift, and
/// the pairing of [StatusColor.fill] with [StatusColor.onFill] is the part
/// that must not be got wrong.
class StatusBadge extends StatelessWidget {
  /// Creates a badge for [status].
  const new({
    required this.status,
    required this.icon,
    this.diameter = 40,
    super.key,
  });

  /// The fill and the ink that is legible on it.
  final StatusColor status;

  /// The glyph, drawn in [StatusColor.onFill].
  final IconData icon;

  /// The disc's size. The glyph is 55 % of it, which keeps the ring of colour
  /// visible at every size this is used at.
  final double diameter;

  @override
  Widget build(BuildContext context) => Container(
    width: diameter,
    height: diameter,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: status.fill, shape: BoxShape.circle),
    // No `semanticsLabel`. Both call sites already name the state in text
    // beside or below the badge, and in a `ListTile` the two are merged into
    // one semantics node -- so labelling the glyph would have TalkBack read
    // the state twice.
    child: Icon(icon, color: status.onFill, size: diameter * 0.55),
  );
}
