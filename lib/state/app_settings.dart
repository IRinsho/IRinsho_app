import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettings extends ChangeNotifier {
  static const _kTheme = 'ir_theme_mode';
  static const _kBlur = 'ir_glass_blur';
  static const _kSpring = 'ir_spring_motion';
  static const _kFontScale = 'ir_note_font_scale';
  static const _kSyncUrl = 'ir_custom_sync_url';
  static const _kEmbyUrl = 'ir_emby_server_url';
  static const _kEmbyKey = 'ir_emby_api_key';
  static const _kEmbyUser = 'ir_emby_user_id';
  static const _kEmbyAnimeOnly = 'ir_emby_anime_only';
  static const _kBgmToken = 'ir_bangumi_token';
  static const _kTmdbKey = 'ir_tmdb_api_key';
  static const _kDanmakuEnabled = 'ir_danmaku_enabled';
  static const _kDanmakuOpacity = 'ir_danmaku_opacity';
  static const _kDanmakuFontScale = 'ir_danmaku_font_scale';
  static const _kDandanAppId = 'ir_dandan_app_id';
  static const _kDandanAppSecret = 'ir_dandan_app_secret';
  static const _kCustomSourceUrl = 'ir_custom_source_url';
  static const _kAnimeSrTier = 'ir_anime_sr_tier'; // 0=基础, 1=性能, 2=质量

  ThemeMode _themeMode = ThemeMode.dark;
  double _glassBlur = 20;
  bool _springMotion = true;
  double _noteFontScale = 1.0;
  String _customSyncUrl = '';
  String _embyServerUrl = '';
  String _embyApiKey = '';
  String _embyUserId = '';
  bool _embyAnimeOnly = true;
  String _bangumiToken = '';
  String _tmdbApiKey = '';
  bool _danmakuEnabled = true;
  double _danmakuOpacity = 0.88;
  double _danmakuFontScale = 1.0;
  String _dandanAppId = '';
  String _dandanAppSecret = '';
  String _customSourceUrl = '';
  int _animeSrTier = 1;

  ThemeMode get themeMode => _themeMode;
  double get glassBlur => _glassBlur;
  bool get springMotion => _springMotion;
  double get noteFontScale => _noteFontScale;
  String get customSyncUrl => _customSyncUrl;
  String get embyServerUrl => _embyServerUrl;
  String get embyApiKey => _embyApiKey;
  String get embyUserId => _embyUserId;
  bool get embyAnimeOnly => _embyAnimeOnly;
  String get bangumiToken => _bangumiToken;
  String get tmdbApiKey => _tmdbApiKey;
  bool get danmakuEnabled => _danmakuEnabled;
  double get danmakuOpacity => _danmakuOpacity;
  double get danmakuFontScale => _danmakuFontScale;
  String get dandanAppId => _dandanAppId;
  String get dandanAppSecret => _dandanAppSecret;
  String get customSourceUrl => _customSourceUrl;
  int get animeSrTier => _animeSrTier;

  bool get hasEmbyConfig => _embyServerUrl.isNotEmpty && _embyApiKey.isNotEmpty;
  bool get hasTmdbKey => _tmdbApiKey.isNotEmpty;
  bool get hasDandanAuth => _dandanAppId.isNotEmpty && _dandanAppSecret.isNotEmpty;
  bool get hasCustomSource => _customSourceUrl.isNotEmpty;

  String get animeSrLabel {
    switch (_animeSrTier) {
      case 0:
        return '基础';
      case 2:
        return '质量';
      default:
        return '性能';
    }
  }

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
    _embyServerUrl = prefs.getString(_kEmbyUrl) ?? '';
    _embyApiKey = prefs.getString(_kEmbyKey) ?? '';
    _embyUserId = prefs.getString(_kEmbyUser) ?? '';
    _embyAnimeOnly = prefs.getBool(_kEmbyAnimeOnly) ?? true;
    _bangumiToken = prefs.getString(_kBgmToken) ?? '';
    _tmdbApiKey = prefs.getString(_kTmdbKey) ?? '';
    _danmakuEnabled = prefs.getBool(_kDanmakuEnabled) ?? true;
    _danmakuOpacity = (prefs.getDouble(_kDanmakuOpacity) ?? 0.88).clamp(0.25, 1.0);
    _danmakuFontScale = (prefs.getDouble(_kDanmakuFontScale) ?? 1.0).clamp(0.75, 1.5);
    _dandanAppId = prefs.getString(_kDandanAppId) ?? '';
    _dandanAppSecret = prefs.getString(_kDandanAppSecret) ?? '';
    _customSourceUrl = prefs.getString(_kCustomSourceUrl) ?? '';
    _animeSrTier = (prefs.getInt(_kAnimeSrTier) ?? 1).clamp(0, 2);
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

  Future<void> saveEmbyConfig({
    required String serverUrl,
    required String apiKey,
    required String userId,
  }) async {
    _embyServerUrl = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
    _embyApiKey = apiKey.trim();
    _embyUserId = userId.trim();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kEmbyUrl, _embyServerUrl);
    await prefs.setString(_kEmbyKey, _embyApiKey);
    await prefs.setString(_kEmbyUser, _embyUserId);
  }

  Future<void> clearEmbyConfig() async {
    _embyServerUrl = '';
    _embyApiKey = '';
    _embyUserId = '';
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kEmbyUrl);
    await prefs.remove(_kEmbyKey);
    await prefs.remove(_kEmbyUser);
  }

  Future<void> setEmbyAnimeOnly(bool value) async {
    _embyAnimeOnly = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kEmbyAnimeOnly, value);
  }

  Future<void> setBangumiToken(String token) async {
    _bangumiToken = token.trim();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kBgmToken, _bangumiToken);
  }

  Future<void> setTmdbApiKey(String key) async {
    _tmdbApiKey = key.trim();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kTmdbKey, _tmdbApiKey);
  }

  Future<void> setDanmakuEnabled(bool value) async {
    _danmakuEnabled = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kDanmakuEnabled, value);
  }

  Future<void> setDanmakuOpacity(double value) async {
    _danmakuOpacity = value.clamp(0.25, 1.0);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kDanmakuOpacity, _danmakuOpacity);
  }

  Future<void> setDanmakuFontScale(double value) async {
    _danmakuFontScale = value.clamp(0.75, 1.5);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kDanmakuFontScale, _danmakuFontScale);
  }

  Future<void> saveDandanAuth({
    required String appId,
    required String appSecret,
  }) async {
    _dandanAppId = appId.trim();
    _dandanAppSecret = appSecret.trim();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kDandanAppId, _dandanAppId);
    await prefs.setString(_kDandanAppSecret, _dandanAppSecret);
  }

  Future<void> setCustomSourceUrl(String url) async {
    _customSourceUrl = url.trim();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kCustomSourceUrl, _customSourceUrl);
  }

  Future<void> setAnimeSrTier(int tier) async {
    _animeSrTier = tier.clamp(0, 2);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kAnimeSrTier, _animeSrTier);
  }
}
