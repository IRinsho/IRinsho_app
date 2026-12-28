import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/secret_store.dart';

class AppSettings extends ChangeNotifier {
  final themeChanges = ValueNotifier<ThemeMode>(ThemeMode.dark);
  final chromeChanges = ValueNotifier<int>(0);
  static const _kTheme = 'ir_theme_mode';
  static const _kBlur = 'ir_glass_blur';
  static const _kSpring = 'ir_spring_motion';
  static const _kFontScale = 'ir_note_font_scale';
  static const _kRecentNote = 'ir_recent_note_id';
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

  // Anime4K 超分档位（5档）+ 双阶段管线（参考图：首段处理 + 后续处理）
  static const _kAnimeSrTier = 'ir_anime_sr_tier';
  static const _kAnimeFirstPass = 'ir_anime_first_pass'; // 0=线条修复, 1=柔和修复, 2=放大降噪
  static const _kAnimeSecondPass = 'ir_anime_second_pass'; // 0=Very Large 2x → Medium 2x, 1=Very Large 2x → 线条修复 → Medium 2x
  // SDR 转 HDR 转换档位（4档：0=关闭, 1=低·500 nit, 2=中·750 nit, 3=高·1000 nit）
  static const _kSdrToHdrTier = 'ir_sdr_to_hdr_tier';

  // 字幕样式设置（默认无黑底，纯描边+微阴影）
  static const _kSubFontSize = 'ir_sub_font_size';
  static const _kSubBorderSize = 'ir_sub_border_size';
  static const _kSubPos = 'ir_sub_pos';
  static const _kSubShadowOffset = 'ir_sub_shadow_offset';
  static const _kSubOverrideAss = 'ir_sub_override_ass';

  // 首页海报轮播设置
  static const _kCarouselSource = 'ir_carousel_source'; // 0=混合, 1=Emby片库, 2=Bangumi新番, 3=Emby收藏, 4=指定Emby合集
  static const _kCarouselCount = 'ir_carousel_count';
  static const _kCarouselIntervalSec = 'ir_carousel_interval_sec';
  static const _kCarouselViewId = 'ir_carousel_view_id';
  static const _kCarouselViewName = 'ir_carousel_view_name';
  static const _kArtworkMode = 'lumiark_artwork_mode';
  static const _kArtworkColor = 'lumiark_artwork_color';

  ThemeMode _themeMode = ThemeMode.dark;
  double _glassBlur = 20;
  bool _springMotion = true;
  double _noteFontScale = 1.0;
  String _recentNoteId = '';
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
  int _animeFirstPass = 0; // 默认：线条修复
  int _animeSecondPass = 1; // 默认：Very Large 2× → 线条修复 → Medium 2×
  int _sdrToHdrTier = 0;

  double _subFontSize = 44.0;
  double _subBorderSize = 2.2;
  double _subPos = 95.0;
  double _subShadowOffset = 1.0;
  bool _subOverrideAss = false;

  int _carouselSource = 0;
  int _carouselCount = 5;
  int _carouselIntervalSec = 0;
  String _artworkMode = 'auto';
  int _artworkColor = 0xFF7775FF;
  String _carouselViewId = '';
  String _carouselViewName = '';

  ThemeMode get themeMode => _themeMode;
  double get glassBlur => _glassBlur;
  bool get springMotion => _springMotion;
  double get noteFontScale => _noteFontScale;
  String get recentNoteId => _recentNoteId;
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
  int get animeFirstPass => _animeFirstPass;
  int get animeSecondPass => _animeSecondPass;
  int get sdrToHdrTier => _sdrToHdrTier;

  double get subFontSize => _subFontSize;
  double get subBorderSize => _subBorderSize;
  double get subPos => _subPos;
  double get subShadowOffset => _subShadowOffset;
  bool get subOverrideAss => _subOverrideAss;

  int get carouselSource => _carouselSource;
  int get carouselCount => _carouselCount;
  int get carouselIntervalSec => _carouselIntervalSec;
  String get artworkMode => _artworkMode;
  int get artworkColor => _artworkColor;
  String get carouselViewId => _carouselViewId;
  String get carouselViewName => _carouselViewName;

  String get carouselSourceLabel {
    switch (_carouselSource) {
      case 1:
        return '仅 Emby 片库';
      case 2:
        return '仅 Bangumi 新番';
      case 3:
        return '仅 Emby 收藏';
      case 4:
        return _carouselViewName.isNotEmpty ? '合集：$_carouselViewName' : '指定 Emby 合集';
      default:
        return '混合（Emby 优先）';
    }
  }

  bool get hasEmbyConfig => _embyServerUrl.isNotEmpty && _embyApiKey.isNotEmpty;
  bool get hasTmdbKey => _tmdbApiKey.isNotEmpty;
  bool get hasDandanAuth => _dandanAppId.isNotEmpty && _dandanAppSecret.isNotEmpty;
  bool get hasCustomSource => _customSourceUrl.isNotEmpty;

  static String animeSrLabelFor(int tier) {
    switch (tier) {
      case 0:
        return '关闭';
      case 1:
        return '轻度线条锐化';
      case 2:
        return '标准线条锐化';
      case 3:
        return '强线条锐化';
      case 4:
        return '极强线条锐化';
      default:
        return '轻度线条锐化';
    }
  }

  static String sdrToHdrLabelFor(int tier) {
    switch (tier) {
      case 1:
        return '低 · 500 nit';
      case 2:
        return '中 · 750 nit';
      case 3:
        return '高 · 1000 nit';
      default:
        return '关闭';
    }
  }

  String get animeSrLabel => animeSrLabelFor(_animeSrTier);
  String get sdrToHdrLabel => sdrToHdrLabelFor(_sdrToHdrTier);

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
    _recentNoteId = prefs.getString(_kRecentNote) ?? '';
    _customSyncUrl = prefs.getString(_kSyncUrl) ?? '';
    _embyServerUrl = prefs.getString(_kEmbyUrl) ?? '';
    _embyApiKey = await SecretStore.read(_kEmbyKey, prefs);
    _embyUserId = prefs.getString(_kEmbyUser) ?? '';
    _embyAnimeOnly = prefs.getBool(_kEmbyAnimeOnly) ?? true;
    _bangumiToken = await SecretStore.read(_kBgmToken, prefs);
    _tmdbApiKey = await SecretStore.read(_kTmdbKey, prefs);
    _danmakuEnabled = prefs.getBool(_kDanmakuEnabled) ?? true;
    _danmakuOpacity = (prefs.getDouble(_kDanmakuOpacity) ?? 0.88).clamp(0.25, 1.0);
    _danmakuFontScale = (prefs.getDouble(_kDanmakuFontScale) ?? 1.0).clamp(0.75, 1.5);
    _dandanAppId = prefs.getString(_kDandanAppId) ?? '';
    _dandanAppSecret = await SecretStore.read(_kDandanAppSecret, prefs);
    _customSourceUrl = prefs.getString(_kCustomSourceUrl) ?? '';
    _animeSrTier = (prefs.getInt(_kAnimeSrTier) ?? 1).clamp(0, 4);
    _animeFirstPass = (prefs.getInt(_kAnimeFirstPass) ?? 0).clamp(0, 2);
    _animeSecondPass = (prefs.getInt(_kAnimeSecondPass) ?? 1).clamp(0, 1);
    _sdrToHdrTier = (prefs.getInt(_kSdrToHdrTier) ?? 0).clamp(0, 3);

    _subFontSize = (prefs.getDouble(_kSubFontSize) ?? 44.0).clamp(24.0, 72.0);
    _subBorderSize = (prefs.getDouble(_kSubBorderSize) ?? 2.2).clamp(0.0, 6.0);
    _subPos = (prefs.getDouble(_kSubPos) ?? 95.0).clamp(60.0, 100.0);
    _subShadowOffset = (prefs.getDouble(_kSubShadowOffset) ?? 1.0).clamp(0.0, 4.0);
    _subOverrideAss = prefs.getBool(_kSubOverrideAss) ?? false;
    _carouselSource = (prefs.getInt(_kCarouselSource) ?? 0).clamp(0, 4);
    _carouselCount = (prefs.getInt(_kCarouselCount) ?? 5).clamp(3, 10);
    final interval = prefs.getInt(_kCarouselIntervalSec) ?? 0;
    _carouselIntervalSec = interval == 0 ? 0 : interval.clamp(3, 15);
    _carouselViewId = prefs.getString(_kCarouselViewId) ?? '';
    _carouselViewName = prefs.getString(_kCarouselViewName) ?? '';
    _artworkMode = prefs.getString(_kArtworkMode) ?? 'auto';
    _artworkColor = prefs.getInt(_kArtworkColor) ?? 0xFF7775FF;
    themeChanges.value = _themeMode;
    notifyListeners();
  }

  Future<void> setArtworkAppearance(String mode, {int? color}) async {
    if (!['auto', 'brand', 'neutral', 'custom'].contains(mode)) return;
    _artworkMode = mode;
    if (color != null) _artworkColor = color;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kArtworkMode, _artworkMode);
    await prefs.setInt(_kArtworkColor, _artworkColor);
  }

  Future<void> recordRecentNote(String id) async {
    if (id.isEmpty || id == _recentNoteId) return;
    _recentNoteId = id;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kRecentNote, id);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    themeChanges.value = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kTheme, mode.name);
  }

  Future<void> setGlassBlur(double value) async {
    _glassBlur = value.clamp(0, 30);
    chromeChanges.value++;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kBlur, _glassBlur);
  }

  Future<void> setSpringMotion(bool value) async {
    _springMotion = value;
    chromeChanges.value++;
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
    await SecretStore.write(_kEmbyKey, apiKey.trim());
    _embyServerUrl = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
    _embyApiKey = apiKey.trim();
    _embyUserId = userId.trim();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kEmbyUrl, _embyServerUrl);
    await prefs.setString(_kEmbyUser, _embyUserId);
  }

  Future<void> clearEmbyConfig() async {
    await SecretStore.write(_kEmbyKey, '');
    _embyServerUrl = '';
    _embyApiKey = '';
    _embyUserId = '';
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kEmbyUrl);
    await prefs.remove(_kEmbyUser);
  }

  Future<void> setEmbyAnimeOnly(bool value) async {
    _embyAnimeOnly = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kEmbyAnimeOnly, value);
  }

  Future<void> setBangumiToken(String token) async {
    await SecretStore.write(_kBgmToken, token.trim());
    _bangumiToken = token.trim();
    notifyListeners();
  }

  Future<void> setTmdbApiKey(String key) async {
    await SecretStore.write(_kTmdbKey, key.trim());
    _tmdbApiKey = key.trim();
    notifyListeners();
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
    await SecretStore.write(_kDandanAppSecret, appSecret.trim());
    _dandanAppId = appId.trim();
    _dandanAppSecret = appSecret.trim();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kDandanAppId, _dandanAppId);
  }

  Future<void> setCustomSourceUrl(String url) async {
    _customSourceUrl = url.trim();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kCustomSourceUrl, _customSourceUrl);
  }

  Future<void> setAnimeSrTier(int tier) async {
    _animeSrTier = tier.clamp(0, 4);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kAnimeSrTier, _animeSrTier);
  }

  Future<void> setAnimeFirstPass(int pass) async {
    _animeFirstPass = pass.clamp(0, 2);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kAnimeFirstPass, _animeFirstPass);
  }

  Future<void> setAnimeSecondPass(int pass) async {
    _animeSecondPass = pass.clamp(0, 1);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kAnimeSecondPass, _animeSecondPass);
  }

  Future<void> setSdrToHdrTier(int tier) async {
    _sdrToHdrTier = tier.clamp(0, 3);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kSdrToHdrTier, _sdrToHdrTier);
  }

  Future<void> setSubFontSize(double value) async {
    _subFontSize = value.clamp(24.0, 72.0);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kSubFontSize, _subFontSize);
  }

  Future<void> setSubBorderSize(double value) async {
    _subBorderSize = value.clamp(0.0, 6.0);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kSubBorderSize, _subBorderSize);
  }

  Future<void> setSubPos(double value) async {
    _subPos = value.clamp(60.0, 100.0);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kSubPos, _subPos);
  }

  Future<void> setSubShadowOffset(double value) async {
    _subShadowOffset = value.clamp(0.0, 4.0);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kSubShadowOffset, _subShadowOffset);
  }

  Future<void> setSubOverrideAss(bool value) async {
    _subOverrideAss = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kSubOverrideAss, value);
  }

  Future<void> resetSubtitleStyle() async {
    _subFontSize = 44.0;
    _subBorderSize = 2.2;
    _subPos = 95.0;
    _subShadowOffset = 1.0;
    _subOverrideAss = false;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kSubFontSize, _subFontSize);
    await prefs.setDouble(_kSubBorderSize, _subBorderSize);
    await prefs.setDouble(_kSubPos, _subPos);
    await prefs.setDouble(_kSubShadowOffset, _subShadowOffset);
    await prefs.setBool(_kSubOverrideAss, _subOverrideAss);
  }

  Future<void> setCarouselSource(int source) async {
    _carouselSource = source.clamp(0, 4);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kCarouselSource, _carouselSource);
  }

  Future<void> setCarouselView({required String id, required String name}) async {
    _carouselViewId = id.trim();
    _carouselViewName = name.trim();
    _carouselSource = _carouselViewId.isNotEmpty ? 4 : 0;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kCarouselViewId, _carouselViewId);
    await prefs.setString(_kCarouselViewName, _carouselViewName);
    await prefs.setInt(_kCarouselSource, _carouselSource);
  }

  Future<void> setCarouselCount(int count) async {
    _carouselCount = count.clamp(3, 10);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kCarouselCount, _carouselCount);
  }

  Future<void> setCarouselIntervalSec(int seconds) async {
    _carouselIntervalSec = seconds == 0 ? 0 : seconds.clamp(3, 15);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kCarouselIntervalSec, _carouselIntervalSec);
  }
}
