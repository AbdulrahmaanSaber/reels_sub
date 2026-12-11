import 'package:flutter/material.dart';

/// ReelsSub 2.0 original visual identity (warm commercial orange + violet slate).
class AppTheme {
  const AppTheme._();

  static const Color brandOrange = Color(0xFFFF7A00);
  static const Color brandGold = Color(0xFFFFD600);
  static const Color brandViolet = Color(0xFF7C5CFF);
  static const Color brandGreen = Color(0xFF00E676);

  static ThemeData get darkTheme {
    const scheme = ColorScheme.dark(
      primary: brandOrange,
      onPrimary: Colors.black,
      primaryContainer: Color(0xFF3A240E),
      onPrimaryContainer: Color(0xFFFFD8B5),
      secondary: brandViolet,
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFF28204A),
      onSecondaryContainer: Color(0xFFE5DEFF),
      surface: Color(0xFF14141C),
      onSurface: Colors.white,
      surfaceContainerHighest: Color(0xFF222230),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: 'Cairo',
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFF0D0D12),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF13131C),
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: const Color(0xFF171722),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Colors.white12),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  static ThemeData get lightTheme {
    const scheme = ColorScheme.light(
      primary: Color(0xFFE56900),
      onPrimary: Colors.white,
      primaryContainer: Color(0xFFFFE4CC),
      onPrimaryContainer: Color(0xFF3D1A00),
      secondary: Color(0xFF6246EA),
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFFECE8FF),
      onSecondaryContainer: Color(0xFF1D0D66),
      surface: Colors.white,
      onSurface: Color(0xFF15151E),
      surfaceContainerHighest: Color(0xFFECECF2),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: 'Cairo',
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFFF6F6FA),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: Color(0xFF15151E),
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0x1F000000)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
