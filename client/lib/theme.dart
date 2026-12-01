import 'package:material_ui/material_ui.dart';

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

  final pillBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(100),
    borderSide: BorderSide(color: colorScheme.primary),
  );

  return ThemeData(
    colorScheme: colorScheme,
    scaffoldBackgroundColor: colorScheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: brandBrown,
      foregroundColor: brandCream,
    ),
    tabBarTheme: TabBarThemeData(unselectedLabelColor: colorScheme.onSecondary.withValues(alpha: 0.7)),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: colorScheme.primary),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      inputDecorationTheme: InputDecorationThemeData(
        isDense: true,
        filled: true,
        enabledBorder: pillBorder,
        focusedBorder: pillBorder,
        prefixIconColor: colorScheme.primary,
        suffixIconColor: colorScheme.primary,
        fillColor: colorScheme.surface,
      ),
      menuStyle: MenuStyle(
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
      ),
      textStyle: TextStyle(
        color: colorScheme.primary,
      ),
    ),
    switchTheme: SwitchThemeData(
      // By default, the thumb of a selected switch turns primaryContainer (orange as well) when hovered, focused or pressed
      // and would vanish on the orange track
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected) && !states.contains(WidgetState.disabled)) {
          return colorScheme.onPrimary;
        }
        return null;
      }),
    ),
    segmentedButtonTheme:SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: colorScheme.primary,
        selectedForegroundColor: colorScheme.onPrimary,
        side: BorderSide(color: colorScheme.primary),
      ),
    ),
  );
}
