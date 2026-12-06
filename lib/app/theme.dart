/// Material 3 theming, light and dark, with dynamic colour when available.
library;

import 'package:material_ui/material_ui.dart';

/// Builds the app's [ThemeData].
abstract final class AppTheme {
  /// The fallback seed colour when the platform offers no dynamic palette.
  static const seed = Color(0xFF2F6B4F);

  /// The light theme, from [dynamicScheme] when the platform supplied one.
  static ThemeData light([ColorScheme? dynamicScheme]) =>
      _build(dynamicScheme ?? ColorScheme.fromSeed(seedColor: seed));

  /// The dark theme, from [dynamicScheme] when the platform supplied one.
  static ThemeData dark([ColorScheme? dynamicScheme]) => _build(
        dynamicScheme ??
            ColorScheme.fromSeed(
              seedColor: seed,
              brightness: Brightness.dark,
            ),
      );

  static ThemeData _build(ColorScheme scheme) => ThemeData(
        colorScheme: scheme,
        // Section 8 requires 48dp touch targets throughout.
        materialTapTargetSize: MaterialTapTargetSize.padded,
        visualDensity: VisualDensity.standard,
        appBarTheme: const AppBarTheme(centerTitle: false),
        listTileTheme: const ListTileThemeData(minVerticalPadding: 12),
      );
}
