import 'package:flutter/material.dart';

class DogPalette {
  static const lightBackground = Color(0xFFF5F5F7), lightCard = Colors.white;
  static const lightText = Color(0xFF1D1D1F),
      lightSecondary = Color(0xFF86868B);
  static const lightBorder = Color(0xFFE5E5EA), lightAccent = Color(0xFF718C79);
  static const darkBackground = Color(0xFF111113), darkCard = Color(0xFF1C1C1E);
  static const darkText = Color(0xFFF5F5F7), darkSecondary = Color(0xFFA1A1A6);
  static const darkBorder = Color(0xFF2C2C2E), darkAccent = Color(0xFF8FA895);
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
        onPrimary: const Color(0xFF102016),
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
            fontWeight: FontWeight.w700,
            letterSpacing: -1.1,
            color: text,
          ),
          headlineMedium: TextStyle(
            fontSize: 27,
            fontWeight: FontWeight.w700,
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: const Color(0xFF102016),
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
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      indicatorColor: accent.withValues(alpha: .15),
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
