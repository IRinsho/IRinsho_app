import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettings extends ChangeNotifier {
  static const _kTheme = 'ir_theme_mode';
  static const _kBlur = 'ir_glass_blur';
  static const _kSpring = 'ir_spring_motion';
  static const _kFontScale = 'ir_note_font_scale';
  static const _kSyncUrl = 'ir_custom_sync_url';

  ThemeMode _themeMode = ThemeMode.dark;
  double _glassBlur = 20;
  bool _springMotion = true;
  double _noteFontScale = 1.0;
  String _customSyncUrl = '';

  ThemeMode get themeMode => _themeMode;
  double get glassBlur => _glassBlur;
  bool get springMotion => _springMotion;
  double get noteFontScale => _noteFontScale;
  String get customSyncUrl => _customSyncUrl;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final mode = prefs.getString(_kTheme);
    if (mode == 'light') {
      _themeMode = ThemeMode.light;
    } else if (mode == 'system') {
      _themeMode = ThemeMode.system;
    } else {
      _themeMode = ThemeMode.dark;
    }
    _glassBlur = (prefs.getDouble(_kBlur) ?? 20).clamp(0, 30);
    _springMotion = prefs.getBool(_kSpring) ?? true;
    _noteFontScale = (prefs.getDouble(_kFontScale) ?? 1.0).clamp(0.85, 1.35);
    _customSyncUrl = prefs.getString(_kSyncUrl) ?? '';
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kTheme, mode.name);
  }

  Future<void> setGlassBlur(double value) async {
    _glassBlur = value.clamp(0, 30);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kBlur, _glassBlur);
  }

  Future<void> setSpringMotion(bool value) async {
    _springMotion = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kSpring, value);
  }

  Future<void> setNoteFontScale(double value) async {
    _noteFontScale = value.clamp(0.85, 1.35);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kFontScale, _noteFontScale);
  }

  Future<void> setCustomSyncUrl(String value) async {
    _customSyncUrl = value.trim();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSyncUrl, _customSyncUrl);
  }
}
