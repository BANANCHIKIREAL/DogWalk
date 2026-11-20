import 'package:flutter/material.dart';

class DogPalette {
  static const lightBackground = Color(0xFFF1F5ED), lightCard = Colors.white;
  static const lightText = Color(0xFF1D1D1F),
      lightSecondary = Color(0xFF86868B);
  static const lightBorder = Color(0xFFDDE6D8), lightAccent = Color(0xFF416534);
  static const darkBackground = Color(0xFF111612), darkCard = Color(0xFF1C231D);
  static const darkText = Color(0xFFEDF2E9), darkSecondary = Color(0xFFA6AFA5);
  static const darkBorder = Color(0xFF333D34), darkAccent = Color(0xFFCAF4A4);
}

ThemeData dogTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final background = dark
      ? DogPalette.darkBackground
      : DogPalette.lightBackground;
  final card = dark ? DogPalette.darkCard : DogPalette.lightCard;
  final text = dark ? DogPalette.darkText : DogPalette.lightText;
  final secondary = dark ? DogPalette.darkSecondary : DogPalette.lightSecondary;
  final border = dark ? DogPalette.darkBorder : DogPalette.lightBorder;
  final accent = dark ? DogPalette.darkAccent : DogPalette.lightAccent;
  final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: brightness)
      .copyWith(
        primary: accent,
        onPrimary: dark ? const Color(0xFF1B2C19) : Colors.white,
        surface: card,
        onSurface: text,
        onSurfaceVariant: secondary,
        outline: border,
        outlineVariant: border,
        surfaceContainerHighest: background,
        secondary: accent,
      );
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    fontFamily: 'Inter',
  );
  return base.copyWith(
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: FadeUpwardsPageTransitionsBuilder()},
    ),
    textTheme: base.textTheme
        .copyWith(
          headlineLarge: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w500,
            letterSpacing: -1.1,
            color: text,
          ),
          headlineMedium: TextStyle(
            fontSize: 27,
            fontWeight: FontWeight.w500,
            letterSpacing: -.8,
            color: text,
          ),
          titleLarge: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            letterSpacing: -.4,
            color: text,
          ),
          titleMedium: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: text,
          ),
          bodyLarge: TextStyle(fontSize: 16, height: 1.45, color: text),
          bodyMedium: TextStyle(fontSize: 14, height: 1.4, color: text),
          bodySmall: TextStyle(fontSize: 12, height: 1.4, color: secondary),
        )
        .apply(fontFamily: 'Inter'),
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      foregroundColor: text,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Inter',
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: text,
      ),
    ),
    cardTheme: CardThemeData(
      color: card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: scheme.onPrimary,
        minimumSize: const Size(48, 54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: text,
        minimumSize: const Size(48, 50),
        side: BorderSide(color: border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: card,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: accent, width: 1.5),
      ),
    ),
    dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      indicatorColor: accent.withValues(alpha: .08),
      height: 72,
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(
          fontFamily: 'Inter',
          fontSize: 10,
          fontWeight: FontWeight.w500,
          color: text,
        ),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
