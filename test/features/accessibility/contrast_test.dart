// Section 8's "sufficient contrast", checked on the theme's colour pairs
// rather than on rendered pixels.
//
// This file exists because `textContrastGuideline` -- used by
// accessibility_test.dart, and genuinely useful -- has a blind spot that was
// measured, not assumed: it evaluates one semantics node at a time, and a
// `ListTile` merges its title and subtitle into a single node. Giving a
// subtitle a 1.8:1 colour and running the guideline over the server list
// passes. The same colour on a bare `Text` fails it. Both were run.
//
// Almost every piece of text in this app is in a `ListTile`, so the guideline
// alone would leave the app's most common text unchecked. The ratios below
// are computed from the theme directly, which has no such blind spot.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/palette.dart';
import 'package:samba_go/app/status_colors.dart';
import 'package:samba_go/app/theme.dart';

/// The relative luminance of [color], per WCAG 2.1.
///
/// Flutter ships `Color.computeLuminance`, which is this formula; it is
/// written out because the test is a claim about WCAG and should be readable
/// as one.
double _luminance(Color color) {
  double channel(double component) => component <= 0.03928
      ? component / 12.92
      : math.pow((component + 0.055) / 1.055, 2.4).toDouble();

  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

/// The WCAG contrast ratio between [a] and [b], from 1 to 21.
double _ratio(Color a, Color b) {
  final first = _luminance(a);
  final second = _luminance(b);
  final lighter = math.max(first, second);
  final darker = math.min(first, second);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  /// The pairs the app actually paints text in, by name.
  ///
  /// Taken from the screens rather than from the full `ColorScheme`: a role
  /// the app never uses is not a defect, and asserting on all of them would
  /// fail on pairs Material never intends to combine.
  Map<String, (Color, Color)> pairsOf(ThemeData theme) {
    final scheme = theme.colorScheme;
    return {
      'body text on the page': (scheme.onSurface, scheme.surface),
      // Subtitles, timestamps, sizes and counts. The lowest-contrast pair
      // Material offers for text, and the one the guideline cannot see
      // inside a ListTile.
      'secondary text on the page': (scheme.onSurfaceVariant, scheme.surface),
      'text in a card': (scheme.onSurface, scheme.surfaceContainer),
      'secondary text in a card': (
        scheme.onSurfaceVariant,
        scheme.surfaceContainer,
      ),
      'a filled button': (scheme.onPrimary, scheme.primary),
      'a tonal button': (
        scheme.onSecondaryContainer,
        scheme.secondaryContainer,
      ),
      'an error message': (scheme.error, scheme.surface),
      'text on an error banner': (
        scheme.onErrorContainer,
        scheme.errorContainer,
      ),
      'the server avatar': (
        scheme.onSecondaryContainer,
        scheme.secondaryContainer,
      ),
    };
  }

  /// WCAG AA for body text. 3:1 is the large-text figure; nothing here is
  /// large, so the stricter one applies throughout.
  const aa = 4.5;

  for (final (name, theme) in [
    ('light', AppTheme.light()),
    ('dark', AppTheme.dark()),
  ]) {
    group('$name theme', () {
      pairsOf(theme).forEach((label, pair) {
        test('$label clears 4.5:1', () {
          final (foreground, background) = pair;

          final ratio = _ratio(foreground, background);

          expect(
            ratio,
            greaterThanOrEqualTo(aa),
            reason:
                '$label is ${ratio.toStringAsFixed(2)}:1, '
                'which fails WCAG AA for body text',
          );
        });
      });
    });
  }

  // The design's status colours, which the `ColorScheme` pairs above cannot
  // reach: they live in a `ThemeExtension` and are deliberately fixed rather
  // than generated, so nothing Material does guarantees them.
  //
  // Two different thresholds, because these colours are used two ways and the
  // standard treats them differently. A filled chip with an icon on it is
  // text-adjacent and held to 4.5:1; a progress bar or a 2.5 px ring is a
  // non-text component and held to 3:1. Both are asserted, because a colour
  // that is fine as a chip can be illegible as a bar -- Folha green is
  // 6.27:1 on its own ink and 2.62:1 against the light window, which is why
  // the app bar's ring is teal.
  group('the status colours', () {
    const status = StatusColors.brand;
    final named = [
      ('queued', status.queued),
      ('running', status.running),
      ('complete', status.complete),
      ('warning', status.warning),
      ('failed', status.failed),
    ];

    for (final (label, pair) in named) {
      test('$label is legible on its own fill', () {
        final ratio = _ratio(pair.onFill, pair.fill);

        expect(
          ratio,
          greaterThanOrEqualTo(aa),
          reason:
              'the $label chip is ${ratio.toStringAsFixed(2)}:1, so its icon '
              'cannot be read on it',
        );
      });
    }

    /// WCAG 1.4.11: a bar, a ring or a chip's edge against the page.
    const nonText = 3.0;

    for (final (window, background) in [
      ('the light window', Palette.lightWindow),
      ('the dark window', Palette.darkWindow),
    ]) {
      test('the progress bar is visible against $window', () {
        // Only the two the bar is actually drawn in. The others are fills
        // with ink on them and are covered above; asserting all five here
        // would fail on green and yellow for a use they do not have.
        for (final (label, pair) in [
          ('running', status.running),
          ('queued', status.queued),
        ]) {
          final ratio = _ratio(pair.fill, background);

          expect(
            ratio,
            greaterThanOrEqualTo(nonText),
            reason:
                'the $label bar is ${ratio.toStringAsFixed(2)}:1 on $window, '
                'below the 3:1 WCAG asks of a non-text component',
          );
        }
      });
    }

    test('and the brand set is what both themes actually carry', () {
      // Without this the group above would be testing a constant rather than
      // the app: a theme that forgot `extensions` would still pass every
      // assertion in it.
      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        expect(theme.extension<StatusColors>(), same(StatusColors.brand));
      }
    });
  });

  group('the formula itself', () {
    // A test of the test. Without these, a bug in `_ratio` that returned a
    // large number for everything would make every assertion above pass.
    test('black on white is 21:1', () {
      expect(_ratio(Colors.black, Colors.white), closeTo(21, 0.01));
    });

    test('white on white is 1:1', () {
      expect(_ratio(Colors.white, Colors.white), closeTo(1, 0.01));
    });

    test('and it does not care which way round the pair is', () {
      expect(
        _ratio(Colors.black, Colors.white),
        closeTo(_ratio(Colors.white, Colors.black), 0.01),
      );
    });

    test('mid grey on white fails AA, which is the case that matters', () {
      // #BBBBBB is the colour the mutation used on a ListTile subtitle, where
      // `textContrastGuideline` passed it. Here it fails, which is the point
      // of the file.
      expect(_ratio(const Color(0xFFBBBBBB), Colors.white), lessThan(4.5));
    });
  });
}
