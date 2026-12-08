/// Material 3 theming, light and dark, on the design's palette.
library;

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/palette.dart';
import 'package:samba_go/app/status_colors.dart';

/// Builds the app's [ThemeData].
abstract final class AppTheme {
  /// The seed colour, when the platform offers no dynamic palette.
  ///
  /// Passista magenta, which the design calls "primary buttons, selection".
  /// It replaces a green that was chosen before there was a palette to choose
  /// from.
  static const Color seed = Palette.passistaMagenta;

  /// The light theme, from [dynamicScheme] when the platform supplied one.
  static ThemeData light([ColorScheme? dynamicScheme]) => _build(
    dynamicScheme == null
        ? _brandScheme(Brightness.light)
        : _onBrandSurfaces(dynamicScheme, Brightness.light),
  );

  /// The dark theme, from [dynamicScheme] when the platform supplied one.
  static ThemeData dark([ColorScheme? dynamicScheme]) => _build(
    dynamicScheme == null
        ? _brandScheme(Brightness.dark)
        : _onBrandSurfaces(dynamicScheme, Brightness.dark),
  );

  /// The scheme the design describes, generated and then corrected.
  ///
  /// `fromSeed` does the tonal work — the containers, the surface tones, the
  /// dozen roles nothing in the design names — and then the roles the design
  /// *does* name are set to its exact values. Generating from magenta and
  /// leaving it there would give a scheme in roughly the right family with
  /// none of the stated colours actually in it.
  static ColorScheme _brandScheme(Brightness brightness) {
    final generated = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
    );
    final light = brightness == Brightness.light;
    return generated.copyWith(
      // "Primary buttons, selection", with white on it: 4.72:1, which is AA
      // for a filled button and is why `onPrimary` is not left to the
      // generator.
      primary: Palette.passistaMagenta,
      onPrimary: Palette.card,
      // The design's windows. These were at first set only on the dynamic
      // path, which was wrong twice over: `app.dart` passes no dynamic
      // scheme, so this is the only path that runs, and a device screenshot
      // showed the page at `#191114` -- the generator's magenta-tinted
      // near-black -- rather than the `#1A0F2B` the design names. A surface
      // the design states outright should not depend on where the rest of
      // the scheme came from.
      surface: light ? Palette.lightWindow : Palette.darkWindow,
      onSurface: light ? Palette.surdoBlack : Palette.card,
      // "Errors, access denied, delete."
      error: light ? Palette.alarmeRed : Palette.ouroYellow,
      onError: light ? Palette.card : Palette.surdoBlack,
      // Alarme red is 5.40:1 as ink on the light window and only 3.11:1 on
      // the dark one, so the dark theme's error role is the design's warning
      // yellow instead — 11.73:1 there. Keeping the red would have been
      // faithful to the swatch and unreadable in the place it matters.
      outlineVariant: light ? Palette.cardBorder : generated.outlineVariant,
    );
  }

  /// A dynamic scheme with the design's windows underneath it.
  ///
  /// Section 8 asks for dynamic colour and the design asks for its own
  /// surfaces, and those are not quite the same request. The compromise:
  /// the wallpaper keeps every accent role it generated, and the page it is
  /// painted on stays the design's — so the app still reads as itself on a
  /// device whose palette has nothing to do with it.
  ///
  /// `onSurface` comes from the design too, because a wallpaper-derived ink
  /// on a fixed background is a pair nobody has measured. These two are
  /// 16.43:1 on light and 18.31:1 on dark.
  static ColorScheme _onBrandSurfaces(
    ColorScheme dynamicScheme,
    Brightness brightness,
  ) => brightness == Brightness.light
      ? dynamicScheme.copyWith(
          surface: Palette.lightWindow,
          onSurface: Palette.surdoBlack,
          outlineVariant: Palette.cardBorder,
        )
      : dynamicScheme.copyWith(
          surface: Palette.darkWindow,
          onSurface: Palette.card,
        );

  /// The title bar, which the design gives to Noite violet.
  ///
  /// "Icon ground, sidebar, title bar" is the caption, and of those three this
  /// app has only a title bar: there is no sidebar on a phone, and the icon is
  /// the launcher's business rather than the frontend's.
  ///
  /// **Light only.** In the dark theme the window is already `#1A0F2B`, which
  /// is Noite violet taken darker -- the same hue at 1.18:1 against it. A
  /// violet bar on a violet page would be a bar you cannot see, so the dark
  /// theme keeps the scheme's surface and the design's ground is the page
  /// itself, which is what it is there for.
  ///
  /// `systemOverlayStyle` has to move with it. `main` sets the bars
  /// transparent for edge-to-edge but says nothing about icon brightness, so
  /// without this the light theme would put dark status-bar icons on a dark
  /// violet bar.
  static AppBarTheme _appBar(ColorScheme scheme) =>
      scheme.brightness == Brightness.light
      ? const AppBarTheme(
          centerTitle: false,
          backgroundColor: Palette.noiteViolet,
          foregroundColor: Palette.card,
          // Material would otherwise blend `surfaceTint` into the bar when
          // content scrolls under it, which on a fixed brand colour reads as
          // the bar changing colour mid-scroll.
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.light,
            statusBarBrightness: Brightness.dark,
          ),
        )
      : const AppBarTheme(centerTitle: false);

  static ThemeData _build(ColorScheme scheme) => ThemeData(
    colorScheme: scheme,
    // Section 8 requires 48dp touch targets throughout.
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    appBarTheme: _appBar(scheme),
    listTileTheme: const ListTileThemeData(minVerticalPadding: 12),
    // The design's cards: a 14 px radius and a hairline border rather than a
    // shadow. Every swatch, every panel in the mockup is drawn this way.
    cardTheme: CardThemeData(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Palette.cardRadius),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    // "Progress bars, active transfer" — Mar teal, and the one place the
    // design names a specific widget.
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Palette.marTeal,
    ),
    // "Primary buttons, selection." A FAB takes `primaryContainer` by
    // default, which the generator keeps muted -- `#6F334C` on the device,
    // a wine that is not in the palette at all. The app's most primary
    // button should be the brand's primary colour: 4.72:1 with white on it.
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: Palette.passistaMagenta,
      foregroundColor: Palette.card,
    ),
    extensions: const [StatusColors.brand],
  );
}
