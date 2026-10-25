import 'package:flutter/material.dart';

/// Colors taken from the app icon (`assets/icon/icon.svg`)
const brandOrange = Color(0xFFE8742B);
const brandBrown = Color(0xFF3A2A22);
const brandCream = Color(0xFFFFF4E6);

ThemeData buildAppTheme() {
  final colorScheme = ColorScheme.fromSeed(
    seedColor: brandOrange,
    dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
  ).copyWith(
    primary: brandOrange,
    onPrimary: Colors.white,
    secondary: brandBrown,
    onSecondary: brandCream,
    surface: brandCream,
    onSurface: brandBrown,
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
