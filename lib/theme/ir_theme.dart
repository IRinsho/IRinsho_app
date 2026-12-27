import 'package:flutter/material.dart';

class IrPalette {
  final bool isDark;
  final Color bg;
  final Color bg2;
  final Color panel;
  final Color panelElevated;
  final Color ink;
  final Color ink2;
  final Color ink3;
  final Color line;
  final Color accent;
  final Color accentLight;
  final Color glassFill;
  final Color glassBorder;
  final Color heroGlow;

  const IrPalette({
    required this.isDark,
    required this.bg,
    required this.bg2,
    required this.panel,
    required this.panelElevated,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.line,
    required this.accent,
    required this.accentLight,
    required this.glassFill,
    required this.glassBorder,
    required this.heroGlow,
  });

  static const dark = IrPalette(
    isDark: true,
    bg: Color(0xFF000000),
    bg2: Color(0xFF0A0A10),
    panel: Color(0xFF14141A),
    panelElevated: Color(0xFF1B1A28),
    ink: Color(0xFFF5F5F7),
    ink2: Color(0xFFA0A2B5),
    ink3: Color(0xFF6D6F82),
    line: Color(0x21FFFFFF),
    accent: Color(0xFF6B5BFF),
    accentLight: Color(0xFFA394FF),
    glassFill: Color(0x9912121B),
    glassBorder: Color(0x30FFFFFF),
    heroGlow: Color(0x4D5B4BFF),
  );

  static const light = IrPalette(
    isDark: false,
    bg: Color(0xFFF5F5FA),
    bg2: Color(0xFFFFFFFF),
    panel: Color(0xFFFFFFFF),
    panelElevated: Color(0xFFF0EEFF),
    ink: Color(0xFF14141D),
    ink2: Color(0xFF53556A),
    ink3: Color(0xFF83869C),
    line: Color(0x1614141D),
    accent: Color(0xFF5B4BFF),
    accentLight: Color(0xFF6B5BFF),
    glassFill: Color(0xB8FFFFFF),
    glassBorder: Color(0x99FFFFFF),
    heroGlow: Color(0x266B5BFF),
  );

  static IrPalette of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }
}

ThemeData buildIrTheme(Brightness brightness) {
  final p = brightness == Brightness.dark ? IrPalette.dark : IrPalette.light;
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    scaffoldBackgroundColor: p.bg,
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: p.accent,
      onPrimary: Colors.white,
      secondary: p.accentLight,
      onSecondary: Colors.white,
      error: const Color(0xFFEF4444),
      onError: Colors.white,
      surface: p.panel,
      onSurface: p.ink,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: p.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.panel,
      hintStyle: TextStyle(color: p.ink3),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.accentLight, width: 1.4),
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: p.accent,
      inactiveTrackColor: p.line,
      thumbColor: p.isDark ? Colors.white : p.accent,
      overlayColor: p.accent.withValues(alpha: 0.16),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.white : p.ink3,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? p.accent : p.line,
      ),
    ),
  );
}
