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
