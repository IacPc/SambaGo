// The theme's own rules, as opposed to the contrast of what it produces.
//
// `contrast_test.dart` measures the colours; this file checks that the ones
// the design states outright actually arrive, which is a different failure.
// It exists because they did not: the design's windows were at first applied
// only on the dynamic-colour path, and since `app.dart` passes no dynamic
// scheme, that path never runs. Nothing failed -- the app simply drew the
// generator's `#191114` where the design says `#1A0F2B`, and it took a
// screenshot off a device and a pixel sample to notice.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/palette.dart';
import 'package:samba_go/app/theme.dart';

void main() {
  group('without a dynamic palette', () {
    test('the light window is the design and so is the primary', () {
      final scheme = AppTheme.light().colorScheme;

      expect(scheme.surface, Palette.lightWindow);
      expect(scheme.onSurface, Palette.surdoBlack);
      expect(scheme.primary, Palette.passistaMagenta);
    });

    test('and the dark window is too', () {
      final scheme = AppTheme.dark().colorScheme;

      expect(scheme.surface, Palette.darkWindow);
      expect(scheme.onSurface, Palette.card);
    });

    test('the dark error role is the warning yellow, not Alarme red', () {
      // Red is 3.11:1 on the dark window, and the error role is mostly text.
      // Asserted because it reads as a mistake and is not one.
      expect(AppTheme.dark().colorScheme.error, Palette.ouroYellow);
      expect(AppTheme.light().colorScheme.error, Palette.alarmeRed);
    });
  });

  group('with a dynamic palette', () {
    // Not reachable from `app.dart`, which calls `AppTheme.light()` with no
    // argument -- section 8 asks for dynamic colour and nothing ever wired
    // it. The parameter is older than this palette, so the behaviour is
    // pinned here rather than left to be rediscovered whenever it is wired.
    ColorScheme wallpaper(Brightness brightness) => ColorScheme.fromSeed(
      seedColor: const Color(0xFF0066CC),
      brightness: brightness,
    );

    test("the accents are the wallpaper's", () {
      final dynamicScheme = wallpaper(Brightness.light);

      final scheme = AppTheme.light(dynamicScheme).colorScheme;

      expect(scheme.primary, dynamicScheme.primary);
      expect(scheme.secondaryContainer, dynamicScheme.secondaryContainer);
    });

    test('but the window underneath them is still the design', () {
      expect(
        AppTheme.light(wallpaper(Brightness.light)).colorScheme.surface,
        Palette.lightWindow,
      );
      expect(
        AppTheme.dark(wallpaper(Brightness.dark)).colorScheme.surface,
        Palette.darkWindow,
      );
    });
  });

  group('the title bar', () {
    test('is Noite violet in the light theme', () {
      final appBar = AppTheme.light().appBarTheme;

      expect(appBar.backgroundColor, Palette.noiteViolet);
      expect(appBar.foregroundColor, Palette.card);
    });

    test(
      'and is left alone in the dark theme, where the page is the ground',
      () {
        // `#1A0F2B` is Noite violet taken darker: 1.18:1 against it. A violet
        // bar on a violet page is a bar nobody can see.
        expect(AppTheme.dark().appBarTheme.backgroundColor, isNull);
      },
    );
  });
}
