import 'package:flutter/material.dart';

/// Colors taken from the app icon (`assets/icon/icon.svg`)
const brandOrange = Color(0xFFE8742B);
const brandBrown = Color(0xFF3A2A22);
const brandCream = Color(0xFFFFF4E6);

/// Darker variant of [brandBrown] used as background in the dark theme
const brandDarkBrown = Color(0xFF241A15);

ThemeData buildAppTheme([Brightness brightness = Brightness.light]) {
  final isDark = brightness == Brightness.dark;
  final colorScheme = ColorScheme.fromSeed(
    seedColor: brandOrange,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
  ).copyWith(
    primary: brandOrange,
    onPrimary: Colors.white,
    secondary: isDark ? brandCream : brandBrown,
    onSecondary: isDark ? brandBrown : brandCream,
    surface: isDark ? brandDarkBrown : brandCream,
    onSurface: isDark ? brandCream : brandBrown,
  );

  return ThemeData(
    colorScheme: colorScheme,
    scaffoldBackgroundColor: colorScheme.surface,
    typography: Typography.material2018(),
    appBarTheme: AppBarTheme(
      backgroundColor: brandBrown,
      foregroundColor: brandCream,
    ),
  );
}
