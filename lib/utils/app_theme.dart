import 'package:flutter/material.dart';

class AppTheme {
  static const Color primaryColor = Color(0xFF0C5A49);
  static const Color backgroundColor = Color(0xFFF7F5EE);
  static const Color surfaceColor = Color(0xFFFFFDF8);
  static const Color textPrimary = Color(0xFF172E26);
  static const Color textSecondary = Color(0xFF485D53);

  static final ThemeData lightTheme = _light();

  static ThemeData _light() {
    final colors =
        ColorScheme.fromSeed(
          seedColor: primaryColor,
          brightness: Brightness.light,
        ).copyWith(
          primary: primaryColor,
          onPrimary: Colors.white,
          primaryContainer: const Color(0xFFD7EFE4),
          onPrimaryContainer: const Color(0xFF153C31),
          secondary: const Color(0xFF7F461B),
          onSecondary: Colors.white,
          secondaryContainer: const Color(0xFFF9E0C5),
          onSecondaryContainer: const Color(0xFF542E12),
          tertiary: const Color(0xFF66532B),
          tertiaryContainer: const Color(0xFFF7EAD0),
          onTertiaryContainer: const Color(0xFF403217),
          surface: surfaceColor,
          onSurface: textPrimary,
          onSurfaceVariant: textSecondary,
          outline: const Color(0xFF6D8075),
          outlineVariant: const Color(0xFFC4D1C7),
        );
    final base = ThemeData(useMaterial3: true, colorScheme: colors);
    final radius = BorderRadius.circular(16);
    final shape = RoundedRectangleBorder(borderRadius: radius);
    return base.copyWith(
      scaffoldBackgroundColor: backgroundColor,
      textTheme: base.textTheme
          .apply(bodyColor: textPrimary, displayColor: textPrimary)
          .copyWith(
            headlineSmall: const TextStyle(
              fontSize: 25,
              color: textPrimary,
              fontWeight: FontWeight.w700,
              height: 1.18,
            ),
            titleLarge: const TextStyle(
              fontSize: 20,
              color: textPrimary,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
            titleMedium: const TextStyle(
              fontSize: 16,
              color: textPrimary,
              fontWeight: FontWeight.w600,
              height: 1.28,
            ),
            bodyMedium: const TextStyle(
              fontSize: 14,
              height: 1.42,
              color: textPrimary,
            ),
            bodySmall: const TextStyle(
              fontSize: 12,
              height: 1.42,
              color: textSecondary,
            ),
          ),
      appBarTheme: const AppBarTheme(
        backgroundColor: backgroundColor,
        foregroundColor: textPrimary,
        elevation: 0,
        centerTitle: false,
        titleSpacing: 16,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: surfaceColor,
        shape: shape.copyWith(side: BorderSide(color: colors.outlineVariant)),
        margin: const EdgeInsets.symmetric(vertical: 4),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
          minimumSize: const Size(44, 48),
          shape: shape,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(44, 48),
          shape: shape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 48),
          side: BorderSide(color: colors.outlineVariant),
          shape: shape,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: colors.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 14,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: shape,
      ),
    );
  }
}
