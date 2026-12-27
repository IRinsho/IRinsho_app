import 'package:flutter/material.dart';

class IrColors {
  static const bg = Color(0xFF000000);
  static const bg2 = Color(0xFF09090D);
  static const panel = Color(0xFF141418);
  static const panelHover = Color(0xFF181726);
  static const ink = Color(0xFFF5F5F7);
  static const ink2 = Color(0xFF9D9EB0);
  static const ink3 = Color(0xFF6C6D80);
  static const line = Color(0x1FFFFFFF);
  static const accent = Color(0xFF6B5BFF);
  static const accentLight = Color(0xFF9C8CFF);
}

ThemeData buildIrTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: IrColors.bg,
    colorScheme: const ColorScheme.dark(
      primary: IrColors.accent,
      secondary: IrColors.accentLight,
      surface: IrColors.panel,
      onPrimary: Colors.white,
      onSurface: IrColors.ink,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: IrColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: IrColors.panel,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: IrColors.line),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: IrColors.panel,
      hintStyle: const TextStyle(color: IrColors.ink3),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: IrColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: IrColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: IrColors.accentLight),
      ),
    ),
  );
}
