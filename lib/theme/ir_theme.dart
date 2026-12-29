import 'package:flutter/material.dart';

abstract final class LumiDesign {
  static const page = 20.0;
  static const gap = 12.0;
  static const section = 30.0;
  static const cardRadius = 14.0;
  static const panelRadius = 20.0;
  static const controlRadius = 12.0;
  static const desktopBreakpoint = 900.0;
  static const maxContentWidth = 900.0;
  static const dockBottomClearance = 114.0;
  static const quick = Duration(milliseconds: 140);
  static const standard = Duration(milliseconds: 220);
  static const transition = Duration(milliseconds: 300);
}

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
    bg: Color(0xFF101114),
    bg2: Color(0xFF15161A),
    panel: Color(0xFF1B1D22),
    panelElevated: Color(0xFF25272D),
    ink: Color(0xFFF5F5F7),
    ink2: Color(0xFFB4B6BF),
    ink3: Color(0xFF9699A5),
    line: Color(0x1FFFFFFF),
    accent: Color(0xFF7775FF),
    accentLight: Color(0xFFAAA8FF),
    glassFill: Color(0xE6212329),
    glassBorder: Color(0x24FFFFFF),
    heroGlow: Color(0x127775FF),
  );

  static const light = IrPalette(
    isDark: false,
    bg: Color(0xFFF5F5F7),
    bg2: Color(0xFFFFFFFF),
    panel: Color(0xFFFFFFFF),
    panelElevated: Color(0xFFEAEAF0),
    ink: Color(0xFF18191D),
    ink2: Color(0xFF50535D),
    ink3: Color(0xFF626570),
    line: Color(0x1718191D),
    accent: Color(0xFF514AD9),
    accentLight: Color(0xFF514AD9),
    glassFill: Color(0xF0FFFFFF),
    glassBorder: Color(0x2118191D),
    heroGlow: Color(0x0C7775FF),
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
    textTheme: TextTheme(
      headlineLarge: TextStyle(fontSize: 32, fontWeight: FontWeight.w700, color: p.ink, height: 1.18),
      headlineMedium: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: p.ink, height: 1.22),
      titleLarge: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: p.ink, height: 1.25),
      titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: p.ink),
      bodyMedium: TextStyle(fontSize: 15, color: p.ink, height: 1.45),
      bodySmall: TextStyle(fontSize: 13, color: p.ink2, height: 1.35),
      labelSmall: TextStyle(fontSize: 12, color: p.ink2, fontWeight: FontWeight.w500),
    ),
    cardTheme: CardThemeData(color: p.panel, elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LumiDesign.cardRadius))),
    dialogTheme: DialogThemeData(backgroundColor: p.panelElevated,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LumiDesign.panelRadius))),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.panelElevated,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(LumiDesign.panelRadius)))),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
      minimumSize: const Size(44, 44), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LumiDesign.controlRadius)))),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LumiDesign.controlRadius)))),
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: p.accent,
      onPrimary: p.isDark ? const Color(0xFF101114) : Colors.white,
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
