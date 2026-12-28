import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/dandanplay_service.dart';
import '../data/emby_service.dart';
import '../data/episode_seasons.dart';
import '../data/playback_chapters.dart';
import '../data/playback_preferences.dart';
import '../data/playback_progress_store.dart';
import '../data/playback_session.dart';
import '../data/system_playback.dart';
import '../data/viewing_store.dart';
import '../state/app_settings.dart';
import '../theme/ir_theme.dart';
import '../widgets/danmaku_overlay.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/media_logo_title.dart';
import 'quality_compare_page.dart';
import 'subtitle_search_page.dart';

class PlayerPage extends StatefulWidget {
  final String itemId;
  final String title;
  final String streamUrl;
  final String? seriesName;
  final int? episodeNumber;
  final int initialPositionTicks;
  final bool preferInitialPosition;
  final bool preferMovie;
  final String? backdropUrl;
  final String? fallbackLogoUrl;
  final List<String> specBadges;
  final List<String> genres;
  final String mediaSourceId;
  final List<EmbyStreamInfo> embySubtitleStreams;
  final String serverLabel;
  final List<EmbyMediaItem> episodesQueue;
  final AppSettings settings;

  const PlayerPage({
    super.key,
    required this.itemId,
    required this.title,
    required this.streamUrl,
    required this.settings,
    this.seriesName,
    this.episodeNumber,
    this.initialPositionTicks = 0,
    this.preferInitialPosition = false,
    this.preferMovie = false,
    this.backdropUrl,
    this.fallbackLogoUrl,
    this.specBadges = const [],
    this.genres = const [],
    this.mediaSourceId = '',
    this.embySubtitleStreams = const [],
    this.serverLabel = 'Emby',
    this.episodesQueue = const [],
  });

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

enum _GestureMode { none, seek, brightness, volume }

class _PlayerPageState extends State<PlayerPage> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Player _player;
  late final VideoController _controller;
  late final AnimationController _loadAnim;
  DateTime _loadStartedAt = DateTime.now();

  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _bufSub;
  StreamSubscription<Tracks>? _tracksSub;
  StreamSubscription<Track>? _trackSub;

  late String _curItemId;
  late String _curTitle;
  late int? _curEpNum;
  late String _curStreamUrl;
  late String _curMediaSourceId;
  List<String> _curSpecBadges = const [];
  List<EmbyStreamInfo> _curEmbySubStreams = const [];
  bool _autoPickedSub = false;
  String? _preloadedNextId;
  List<PlaybackChapter> _chapters = const [];
  Duration? _sliderPreview;
  Duration _dragBase = Duration.zero;
  bool _cancelNext = false;
  bool _advancing = false;
  StreamSubscription<bool>? _completedSub;
  DateTime? _watchAnchor;
  Timer? _watchTimer;
  bool _foreground = true;
  int _lastReportedSec = -1;

  Duration _position = Duration.zero;
  Duration _buffered = Duration.zero;
  Duration _duration = Duration.zero;
  bool _playing = false;
  bool _buffering = true;
  bool _initialLoading = true;
  bool _hasFirstFrame = false;
  bool _showControls = true;
  bool _locked = false;
  bool _fillScreen = false;
  double _rate = 1.0;
  double? _savedRateBeforeHold;
  String? _error;

  // Gesture HUD state
  _GestureMode _gestureMode = _GestureMode.none;
  double _dragStartX = 0;
  double _dragStartY = 0;
  Duration _seekPreview = Duration.zero;
  double _brightness = 1.0; // 0.2 ~ 1.0 视觉遮罩模拟亮度调节
  double _volume = 100.0; // 0 ~ 100
  String? _hudBadgeText;
  IconData? _hudBadgeIcon;
  Timer? _hudHideTimer;

  // Tracks state
  List<AudioTrack> _audioTracks = const [];
  List<SubtitleTrack> _subtitleTracks = const [];
  AudioTrack? _activeAudio;
  SubtitleTrack? _activeSubtitle;

  // Danmaku state
  late bool _danmakuEnabled;
  bool _danmakuLoading = false;
  String? _danmakuHint;
  List<DanmakuComment> _comments = const [];

  // 画面增强：Anime4K 5 档（0=关闭, 1=细节复原·快速, 2=细节复原·高质量, 3=强化细节复原·快速, 4=强化细节复原·高质量）
  late int _srTier;
  // 双阶段管线（参考图：首段处理 0=线条修复/1=柔和修复/2=放大降噪；后续处理 0=2×→2×/1=2×→线条修复→2×）


  // SDR 转 HDR 4 档（0=关闭, 1=低·500 nit, 2=中·750 nit, 3=高·1000 nit）

  bool _showEnhancePanel = false;
  String _preset = 'anime';
  Map<String, dynamic> _playPrefs = {};
  Timer? _stallTimer, _retryTimer;
  int _retryCount = 0;
  bool _recovering = false, _closing = false;
  Duration _recoveryStart = Duration.zero;
  final _session = PlaybackSession();
  Future<void> _positionWrites = Future.value();
  Future<void> _progressWrites = Future.value();
  bool _restoredAudio = false, _restoredSubtitle = false;
  int _lastPositionPaint = -1;
  bool get _networkStream => _curStreamUrl.startsWith('https://') || _curStreamUrl.startsWith('http://');
  DateTime? _lastSystemUpdate;
  final Set<String> _resolvedPositions = {};
  String get _preferenceScope => widget.settings.embyServerUrl + '|' + (widget.seriesName?.isNotEmpty == true ? widget.seriesName! : _curItemId);

  Future<void> _loadPlaybackPrefs() async {
    _playPrefs = await PlaybackPreferences.load(_preferenceScope);
    if (!mounted) return;
    setState(() {
      _preset = _playPrefs['preset'] as String? ?? 'anime';
      _srTier = (_playPrefs['tier'] as num?)?.toInt().clamp(0, 4) ?? _srTier;
      _rate = (_playPrefs['rate'] as num?)?.toDouble().clamp(.5, 2.0) ?? 1;
      _fillScreen = _playPrefs['fill'] == true;
    });
  }

  Future<void> _savePlaybackPrefs() async {
    _playPrefs.addAll({'preset': _preset, 'tier': _srTier, 'rate': _rate, 'fill': _fillScreen});
    await PlaybackPreferences.save(_preferenceScope, Map.of(_playPrefs));
  }
  Map<String, dynamic> _trackKey(String id, String? title, String? language) =>
      {'id': id, 'title': title ?? '', 'language': language ?? ''};
  bool _matchesTrack(Map saved, String id, String? title, String? language) {
    final lang = (saved['language'] as String? ?? '').toLowerCase();
    final name = (saved['title'] as String? ?? '').toLowerCase();
    if (lang.isNotEmpty) return lang == (language ?? '').toLowerCase() &&
      (name.isEmpty || name == (title ?? '').toLowerCase());
    if (name.isNotEmpty) return name == (title ?? '').toLowerCase();
    return saved['id'] == id;
  }
  Future<bool> _restoreTracks(List<AudioTrack> audio, List<SubtitleTrack> subs) async {
    if (_restoredAudio && _restoredSubtitle) return false;
    final a = _playPrefs['audio'], sub = _playPrefs['subtitle'];
    if (!_restoredAudio && audio.isNotEmpty && a is Map) {
      final track = audio.where((t) => _matchesTrack(a, t.id, t.title, t.language)).firstOrNull;
      if (track != null) { _restoredAudio = true; await _player.setAudioTrack(track); }
    }
    if (!_restoredSubtitle && sub is Map) {
      if (sub['id'] == 'no') { _restoredSubtitle = true; _autoPickedSub = true; await _player.setSubtitleTrack(SubtitleTrack.no()); return true; }
      final track = subs.where((t) => _matchesTrack(sub, t.id, t.title, t.language)).firstOrNull;
      if (track != null) { _restoredSubtitle = true; _autoPickedSub = true; await _player.setSubtitleTrack(track); return true; }
      final external = _curEmbySubStreams.where((t) =>
        (sub['language'] as String? ?? '').isNotEmpty && t.language == sub['language'] &&
        ((sub['title'] as String? ?? '').isEmpty || t.displayTitle == sub['title'])).firstOrNull;
      if (external != null && widget.settings.hasEmbyConfig) {
        _restoredSubtitle = true;
        final s = widget.settings;
        final url = EmbyService.subtitleStreamUrl(serverUrl: s.embyServerUrl, apiKey: s.embyApiKey,
          itemId: _curItemId, mediaSourceId: _curMediaSourceId, streamIndex: external.index, codec: external.codec);
        _autoPickedSub = true;
        await _player.setSubtitleTrack(SubtitleTrack.uri(url, title: external.displayTitle, language: external.language));
        return true;
      }
    }
    return false;
  }

  Future<void> _choosePreset() async {
    final value = await showDialog<String>(context: context, builder: (ctx) => SimpleDialog(
      title: const Text('画质预设'), children: [
        for (final p in [('original', '原始画质'), ('anime', '动漫线稿'), ('film', '真人影视'), ('low', '低清修复')])
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, p.$1), child: ListTile(
            title: Text(p.$2), trailing: _preset == p.$1 ? const Icon(Icons.check) : null)),
      ]));
    if (value == null || !mounted) return;
    setState(() { _preset = value; _srTier = switch (value) { 'anime' => 1, 'low' => 2, _ => 0 }; });
    await _applyVideoEnhancements();
    await _savePlaybackPrefs();
  }

  void _systemUpdate({bool force = false}) {
    final now = DateTime.now();
    if (!force && _lastSystemUpdate != null && now.difference(_lastSystemUpdate!).inSeconds < 3) return;
    _lastSystemUpdate = now;
    final i = widget.episodesQueue.indexWhere((e) => e.id == _curItemId);
    unawaited(SystemPlayback.update({'title': _curTitle, 'playing': _playing, 'position': _position.inMilliseconds,
      'duration': _duration.inMilliseconds, 'rate': _rate, 'next': i >= 0 && i + 1 < widget.episodesQueue.length, 'previous': i > 0}));
  }
  Future<void> _systemAction(String action, int position) async {
    if (!mounted || _closing) return;
    switch (action) {
      case 'play': _session.wantsPlayback = true; await _player.play(); break;
      case 'pause': _cancelRecovery(); await _player.pause(); break;
      case 'seek': await _player.seek(Duration(milliseconds: position.clamp(0, _duration.inMilliseconds))); break;
      case 'next': await _playNextEpisode(); break;
      case 'previous':
        final i = widget.episodesQueue.indexWhere((e) => e.id == _curItemId);
        if (i > 0) await _switchEpisode(widget.episodesQueue[i - 1]);
        break;
    }
  }

  void _cancelRecovery() {
    _session.wantsPlayback = false;
    _retryTimer?.cancel(); _stallTimer?.cancel();
    if (_retryCount > 0 && mounted) setState(() => _retryCount = 0);
  }
  Future<void> _togglePlayback() async {
    if (_playing || _retryCount > 0) { _cancelRecovery(); unawaited(SystemPlayback.userPaused()); await _player.pause(); }
    else { _session.wantsPlayback = true; await _player.play(); }
  }
  Future<void> _manualRetry() async {
    _session.wantsPlayback = true;
    _retryTimer?.cancel(); _stallTimer?.cancel();
    if (_recoveryStart == Duration.zero) _recoveryStart = _position;
    setState(() { _error = null; _retryCount = 1; _initialLoading = false; });
    await _recover();
  }

  void _scheduleRecovery() {
    if (!mounted || _closing || !_session.wantsPlayback || !_networkStream || _recovering || _retryTimer?.isActive == true) return;
    _stallTimer?.cancel();
    if (_retryCount >= 4) {
      setState(() { _error = '网络连接中断，请检查网络后重试。'; _initialLoading = false; });
      return;
    }
    if (_retryCount == 0) _recoveryStart = _position;
    final delay = [1, 2, 4, 8][_retryCount++];
    setState(() {});
    _retryTimer = Timer(Duration(seconds: delay), () => _recover());
  }
  Future<void> _recover() async {
    if (!mounted || _closing || !_session.wantsPlayback || _recovering) return;
    final ticket = _session.generation;
    _recovering = true;
    var failed = false;
    try {
      await _session.run(ticket, () async {
        if (!mounted || !_session.wantsPlayback) return;
        await _player.open(Media(_curStreamUrl, start: _recoveryStart), play: _session.wantsPlayback);
        if (!mounted || !_session.isCurrent(ticket)) return;
        if (!_session.wantsPlayback) await _player.pause();
        await _applySubtitleProperties();
      });
    } catch (_) {
      failed = true;
    } finally {
      _recovering = false;
    }
    if (!mounted || !_session.isCurrent(ticket) || !_session.wantsPlayback) return;
    if (failed) {
      _scheduleRecovery();
      return;
    }
    _stallTimer?.cancel();
    _stallTimer = Timer(const Duration(seconds: 15), () {
      if (mounted && _retryCount > 0) _scheduleRecovery();
    });
  }
  Future<int> _resolveStart(int serverTicks, int localSeconds) async {
    if (widget.preferInitialPosition && _curItemId == widget.itemId) return serverTicks ~/ 10000000;
    final server = serverTicks ~/ 10000000;
    if (!PlaybackPosition.needsChoice(server, localSeconds) || _resolvedPositions.contains(_curItemId)) {
      return PlaybackPosition.suggested(server, localSeconds);
    }
    _resolvedPositions.add(_curItemId);
    if (!mounted) return server;
    return await showDialog<int>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('选择继续位置'), content: const Text('本机与 Emby 记录的播放位置不同。'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, localSeconds),
        child: Text('本机 ' + _fmt(Duration(seconds: localSeconds)))),
        FilledButton(onPressed: () => Navigator.pop(ctx, server), child: Text('Emby ' + _fmt(Duration(seconds: server))))],
    )) ?? server;
  }
  int _sidePanel = 0;
  int? _sideSeason;

  void _openSideEpisodes() {
    final current = widget.episodesQueue.where((e) => e.id == _curItemId).firstOrNull;
    setState(() { _sideSeason = current?.parentIndexNumber; _sidePanel = _sidePanel == 1 ? 0 : 1; });
  }

  Widget _landscapePanel() {
    final seasons = groupEpisodesBySeason(widget.episodesQueue);
    final season = seasons.containsKey(_sideSeason) ? _sideSeason : seasons.keys.firstOrNull;
    return Material(color: const Color(0xF0181C2B), child: SafeArea(child: Column(children: [
      Row(children: [
        Expanded(child: Padding(padding: const EdgeInsets.only(left: 16), child: Text(_sidePanel == 1 ? '选集' : '播放设置',
          style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)))),
        IconButton(onPressed: () => setState(() => _sidePanel = 0), icon: const Icon(Icons.close, color: Colors.white70)),
      ]),
      const Divider(color: Colors.white24, height: 1),
      Expanded(child: ListView(children: _sidePanel == 1 ? [
        for (final key in seasons.keys) RadioListTile<int>(value: key, groupValue: season,
          title: Text(seasonLabel(key), style: const TextStyle(color: Colors.white)),
          onChanged: (v) => setState(() => _sideSeason = v)),
        for (final ep in seasons[season] ?? const <EmbyMediaItem>[]) ListTile(
          title: Text(ep.episodeCode + ' · ' + ep.name, style: TextStyle(color: ep.id == _curItemId ? Colors.amber : Colors.white)),
          onTap: () { setState(() => _sidePanel = 0); if (ep.id != _curItemId) _switchEpisode(ep); }),
      ] : [
        ListTile(title: const Text('线条锐化', style: TextStyle(color: Colors.white)),
          subtitle: Slider(value: _srTier.toDouble(), min: 0, max: 4, divisions: 4,
            label: AppSettings.animeSrLabelFor(_srTier), onChanged: (v) async {
              setState(() => _srTier = v.round()); await _applyVideoEnhancements();
            })),
        for (final action in [('字幕与样式', _showSubtitleSheet), ('音频轨道', _showAudioSheet),
          ('弹幕', _showDanmakuSheet), ('全部播放设置', _showPlaybackSettings)])
          ListTile(title: Text(action.$1, style: const TextStyle(color: Colors.white)),
            onTap: () { setState(() => _sidePanel = 0); action.$2(); }),
      ])),
    ])));
  }

  String get _resumeKey => PlaybackPosition.key(widget.settings.embyServerUrl, _curItemId, user: widget.settings.embyUserId);
  String get _legacyResumeKey => 'ir_emby_pos_$_curItemId';

  void _beginWatch() {
    if (_foreground && _playing && !_buffering && _hasFirstFrame) _watchAnchor ??= DateTime.now();
  }

  void _flushWatch({bool restart = false}) {
    final anchor = _watchAnchor;
    _watchAnchor = null;
    if (anchor != null) {
      final seconds = DateTime.now().difference(anchor).inSeconds.clamp(0, 20);
      if (seconds > 0) {
        unawaited(ViewingStore.instance.record(itemId: _curItemId, title: _curTitle,
          series: widget.seriesName ?? _curTitle, seconds: seconds, genres: widget.genres).catchError((Object _) {}));
      }
    }
    if (restart) _beginWatch();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) { _beginWatch(); } else { _flushWatch(); }
  }

  EmbyMediaItem? get _nextEpisode {
    final index = widget.episodesQueue.indexWhere((e) => e.id == _curItemId);
    return index >= 0 && index + 1 < widget.episodesQueue.length ? widget.episodesQueue[index + 1] : null;
  }

  PlaybackChapter? _chapterAt(Duration position) {
    PlaybackChapter? found;
    for (final chapter in _chapters) {
      if (chapter.start > position) break;
      found = chapter;
    }
    return found;
  }

  Future<void> _loadChapters() async {
    final id = _curItemId;
    if (!widget.settings.hasEmbyConfig || id.startsWith('direct_')) return;
    try {
      final chapters = await fetchPlaybackChapters(server: widget.settings.embyServerUrl,
        apiKey: widget.settings.embyApiKey, itemId: id);
      if (mounted && _curItemId == id) setState(() => _chapters = chapters);
    } catch (_) {
      // Chapter metadata is optional.
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _watchTimer = Timer.periodic(const Duration(seconds: 15), (_) => _flushWatch(restart: true));
    _curItemId = widget.itemId;
    _curTitle = widget.title;
    _curEpNum = widget.episodeNumber;
    _curStreamUrl = widget.streamUrl;
    _curMediaSourceId = widget.mediaSourceId;
    _curSpecBadges = widget.specBadges;
    _curEmbySubStreams = widget.embySubtitleStreams;
    _danmakuEnabled = widget.settings.danmakuEnabled;
    _srTier = widget.settings.animeSrTier;




    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    _loadAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _loadStartedAt = DateTime.now();

    _player = Player(
      configuration: const PlayerConfiguration(
        bufferSize: 64 * 1024 * 1024,
      ),
    );
    _controller = VideoController(_player);
    _initPlayback();
    _loadDanmakuAuto();
  }

  Future<void> _configureMpvProperties() async {
    await _applyAudioProperties();
    await _applySubtitleProperties();
    await _applyVideoEnhancements();
  }

  /// 修复 Android 音频输出爆音、不同步、倍速变调或无声问题
  Future<void> _applyAudioProperties() async {
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    try {
      await platform.setProperty('audio-pitch-correction', 'yes');
      await platform.setProperty('audio-buffer', '0.25');
      await platform.setProperty('audio-stream-silence', 'no');
      await platform.setProperty('gapless-audio', 'no');
      await platform.setProperty('volume-max', '150');
      await platform.setProperty('alang', 'jpn,ja,chi,zho,zh,eng,en');
      await platform.setProperty('ao', 'audiotrack,opensles');
      // 增强 HTTP 流媒体断线自动重连，降低播放中瞬时 ffurl_read 报错概率
      await platform.setProperty('demuxer-lavf-o', 'reconnect=1,reconnect_streamed=1,reconnect_delay_max=5');
    } catch (_) {}
  }

  /// 应用全格式字幕兼容性修复：关闭副字幕轨与强制时间修正，彻底解决字幕重叠与黑底问题
  Future<void> _applySubtitleProperties() async {
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    final s = widget.settings;
    try {
      // 关键修复：强制关闭副字幕轨道，避免双轨同时渲染造成重叠
      await platform.setProperty('secondary-sid', 'no');
      await platform.setProperty('sub-visibility', 'yes');
      await platform.setProperty('sub-ass', 'yes');
      await platform.setProperty('embeddedfonts', 'yes');
      // 仅自动加载完全匹配的外挂字幕，避免重复挂载
      await platform.setProperty('sub-auto', 'exact');
      await platform.setProperty('slang', 'chi,zho,zh,chs,sc,jpn,ja,eng,en');
      await platform.setProperty('sub-codepage', 'auto');
      // 关键修复：ASS/SSA 字幕时间轴本身精确，开启 sub-fix-timing 会拉长前句导致前后重叠
      await platform.setProperty('sub-fix-timing', 'no');
      await platform.setProperty('sub-ass-vsfilter-aspect-compat', 'yes');
      await platform.setProperty('sub-ass-force-margins', 'no');
      await platform.setProperty('blend-subtitles', 'no');
      await platform.setProperty('sub-scale-by-window', 'yes');
      // 关键：强制透明背景、纯描边+阴影，彻底消除黑底方框
      await platform.setProperty('sub-border-style', 'outline-and-shadow');
      await platform.setProperty('sub-back-color', '#00000000');
      await platform.setProperty('sub-color', '#FFFFFFFF');
      await platform.setProperty('sub-border-color', '#FF000000');
      await platform.setProperty('sub-shadow-color', '#80000000');
      await platform.setProperty('sub-font-size', s.subFontSize.round().toString());
      await platform.setProperty('sub-border-size', s.subBorderSize.toStringAsFixed(1));
      await platform.setProperty('sub-shadow-offset', s.subShadowOffset.toStringAsFixed(1));
      // 仅在开启「覆盖 ASS 原生样式」时强制覆盖 ASS 定位，避免破坏 \pos() 与上下双行排版导致重叠
      if (s.subOverrideAss) {
        await platform.setProperty('sub-ass-override', 'force');
        await platform.setProperty('sub-ass-style-overrides', 'yes');
        await platform.setProperty('sub-pos', s.subPos.round().toString());
      } else {
        await platform.setProperty('sub-ass-override', 'no');
        await platform.setProperty('sub-ass-style-overrides', 'no');
        await platform.setProperty('sub-pos', '96');
      }
    } catch (_) {}
  }

  /// 在内封轨道中自动选择最佳字幕（简体中文 > 中文 > 日语 > 第一条有效轨道）
  SubtitleTrack? _pickPreferredSubtitle(List<SubtitleTrack> tracks) {
    final candidates = tracks.where((t) => t.id != 'no' && t.id != 'auto').toList();
    if (candidates.isEmpty) return null;

    int score(SubtitleTrack t) {
      final meta = '${t.language ?? ''} ${t.title ?? ''} ${t.id}'.toLowerCase();
      if (meta.contains('chs') || meta.contains('sc') || meta.contains('zh-cn') || meta.contains('简')) {
        return 100;
      }
      if (meta.contains('chi') || meta.contains('zho') || meta.contains('zh') || meta.contains('中')) {
        return 85;
      }
      if (meta.contains('cht') || meta.contains('tc') || meta.contains('繁')) {
        return 75;
      }
      if (meta.contains('jpn') || meta.contains('ja') || meta.contains('日')) {
        return 50;
      }
      if (meta.contains('eng') || meta.contains('en')) {
        return 30;
      }
      return 10;
    }

    candidates.sort((a, b) => score(b).compareTo(score(a)));
    return candidates.first;
  }

  Future<void> _setMpv(String name, String value) async {
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    try {
      await platform.setProperty(name, value);
    } catch (_) {
      // Some builds do not expose every renderer option.
    }
  }

  Future<String> _sharpShader(int tier) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/lumiark-line-v2-$tier.glsl');
    if (!await file.exists()) {
      final source = await rootBundle.loadString('assets/shaders/line_sharp.glsl');
      final strength = [0.0, 0.45, 0.7, 1.0, 1.3][tier];
      await file.writeAsString(source.replaceFirst('STRENGTH 0.65', 'STRENGTH $strength'), flush: true);
    }
    return file.path;
  }

  Future<void> _applyVideoEnhancements() async {
    final shaders = <String>[];
    if (_srTier > 0) {
      shaders.add(await _sharpShader(_srTier));
    }
    await _setMpv('scale', _preset == 'original' ? 'bilinear' : _srTier >= 3 ? 'ewa_lanczossharp' : 'spline36');
    await _setMpv('dscale', 'mitchell');
    await _setMpv('cscale', 'spline36');
    await _setMpv('scale-antiring', '0.7');
    await _setMpv('sharpen', '0');
    await _setMpv('deband', _preset == 'low' || _preset == 'film' ? 'yes' : 'no');
    await _setMpv('deband-iterations', _preset == 'low' ? '2' : '1');
    await _setMpv('target-peak', 'auto');
    await _setMpv('hdr-compute-peak', 'auto');
    await _setMpv('brightness', '0');
    await _setMpv('contrast', '0');
    await _setMpv('gamma', '0');
    await _setMpv('saturation', '0');
    await _setMpv('glsl-shaders', shaders.join(Platform.isWindows ? ';' : ':'));
  }

  Future<void> _openNativeHdr() async {
    if (!Platform.isAndroid) return;
    final wasPlaying = _playing;
    await _player.pause();
    final start = _position;
    try {
      final result = await const MethodChannel('lumiark/native_hdr').invokeMapMethod<String, dynamic>(
        'play', {'url': _curStreamUrl, 'position': start.inMilliseconds},
      );
      if (!mounted) return;
      final ms = (result?['position'] as num?)?.toInt() ?? 0;
      if (ms > 0) {
        final position = Duration(milliseconds: ms);
        await _persistPosition(_resumeKey, position, _duration, legacyKey: _legacyResumeKey);
        await _player.seek(position);
      }
    } catch (_) {
      if (mounted) _flashHud(Icons.error_outline, '无法打开原生播放器');
    } finally {
      if (mounted && wasPlaying) await _player.play();
    }
  }
  void _finishInitialLoading() {
    if (!_initialLoading) return;
    final elapsed = DateTime.now().difference(_loadStartedAt).inMilliseconds;
    final waitMs = (650 - elapsed).clamp(0, 650);
    Future<void>.delayed(Duration(milliseconds: waitMs), () {
      if (mounted && _initialLoading) {
        setState(() => _initialLoading = false);
      }
    });
  }

  Future<void> _maybePreloadNext() async {
    if (widget.episodesQueue.isEmpty || _duration <= Duration.zero) return;
    final remaining = _duration - _position;
    final frac = _position.inMilliseconds / _duration.inMilliseconds;
    if (frac < 0.80 && remaining.inSeconds > 180) return;

    final idx = widget.episodesQueue.indexWhere((e) => e.id == _curItemId);
    if (idx < 0 || idx + 1 >= widget.episodesQueue.length) return;
    final nextEp = widget.episodesQueue[idx + 1];
    if (_preloadedNextId == nextEp.id) return;
    _preloadedNextId = nextEp.id;

    final url = EmbyService.streamUrl(
      serverUrl: widget.settings.embyServerUrl,
      apiKey: widget.settings.embyApiKey,
      itemId: nextEp.id,
    );
    try {
      final client = http.Client();
      final req = http.Request('GET', Uri.parse(url));
      req.headers['Range'] = 'bytes=0-65535';
      final res = await client.send(req).timeout(const Duration(seconds: 6));
      await res.stream.drain<void>();
      client.close();
    } catch (_) {}
  }

  Future<void> _initPlayback() async {
    final ticket = _session.generation;
    SystemPlayback.listen(_systemAction);
    await _loadPlaybackPrefs();
    if (!mounted) return;
    _player.stream.playing.listen((v) {
      if (mounted) {
        if (!v) _flushWatch();
        setState(() => _playing = v);
        if (v) _beginWatch();
        _reportProgressToEmby(isPaused: !v);
        _systemUpdate(force: true);
      }
    });
    _player.stream.buffering.listen((v) {
      if (!mounted) return;
      if (v) _flushWatch();
      setState(() => _buffering = v);
      if (!v) _beginWatch();
      if (!v && _hasFirstFrame) _finishInitialLoading();
      _stallTimer?.cancel();
      if (v && _hasFirstFrame && _playing && _networkStream) {
        _stallTimer = Timer(const Duration(seconds: 12), () => _scheduleRecovery());
      }
    });
    _player.stream.duration.listen((d) {
      if (mounted) setState(() => _duration = d);
    });
    _bufSub = _player.stream.buffer.listen((b) {
      if (!mounted) return;
      _buffered = b;
      if (_showControls) setState(() {});
    });
    _player.stream.volume.listen((v) {
      if (mounted && _gestureMode != _GestureMode.volume) _volume = v.clamp(0, 100);
    });
    _player.stream.error.listen((err) {
      if (!mounted || err.isEmpty) return;
      final lower = err.toLowerCase();
      // 过滤播放中常见的瞬时网络/读取/字幕抖动警告（如 ffurl_read returned 0xdfb9b0bb），避免遮挡画面
      final isTransient = lower.contains('ffurl_read') ||
          lower.contains('0xdfb9b0bb') ||
          lower.contains('reconnect') ||
          lower.contains('avformat') ||
          lower.contains('tcp') ||
          lower.contains('tls') ||
          lower.contains('eof') ||
          lower.contains('timeout') ||
          lower.contains('sub');
      if (_hasFirstFrame && _networkStream && (isTransient || lower.contains('http') || lower.contains('network'))) {
        _scheduleRecovery();
        return;
      }
      if (isTransient || _hasFirstFrame) {
        return;
      }
      setState(() => _error = err);
    });
    _completedSub = _player.stream.completed.listen((completed) async {
      if (!completed || !mounted || _cancelNext || _advancing || _nextEpisode == null) return;
      if (_duration > Duration.zero && _position < _duration - const Duration(seconds: 8)) {
        if (_networkStream) _scheduleRecovery();
        return;
      }
      _advancing = true;
      try { await _playNextEpisode(); } finally { _advancing = false; }
    });
    _posSub = _player.stream.position.listen((pos) {
      if (!mounted) return;
      final clearedError = _error != null && pos > Duration.zero;
      if (clearedError) {
        _error = null;
      }
      _position = pos;
      final nearEnd = _duration > Duration.zero && _duration - pos <= const Duration(seconds: 15);
      final paint = _showControls ? pos.inMilliseconds ~/ 250 : nearEnd ? pos.inSeconds : -1;
      if (clearedError || paint != _lastPositionPaint) {
        _lastPositionPaint = paint;
        setState(() {});
      }
      _systemUpdate();
      if (_retryCount > 0 && !_recovering && pos > _recoveryStart + const Duration(seconds: 5)) {
        _retryCount = 0;
        _retryTimer?.cancel();
      }
      if (!_hasFirstFrame && pos > Duration.zero) {
        _hasFirstFrame = true;
        _beginWatch();
        _finishInitialLoading();
      }
      _maybePreloadNext();
      if (pos.inSeconds >= 5 && (pos.inSeconds - _lastReportedSec).abs() >= 15) {
        _lastReportedSec = pos.inSeconds;
        _reportProgressToEmby(isPaused: !_playing);
        unawaited(_persistPosition(_resumeKey, pos, _duration, legacyKey: _legacyResumeKey).catchError((Object _) {}));
      }
    });
    _tracksSub = _player.stream.tracks.listen((tracks) async {
      if (!mounted) return;
      setState(() {
        _audioTracks = tracks.audio;
        _subtitleTracks = tracks.subtitle;
      });
      final restored = await _restoreTracks(tracks.audio, tracks.subtitle);
      if (!restored && !_autoPickedSub && (_activeSubtitle == null || _activeSubtitle!.id == 'no')) {
        final preferred = _pickPreferredSubtitle(tracks.subtitle);
        if (preferred != null) {
          _autoPickedSub = true;
          _player.setSubtitleTrack(preferred);
        }
      }
    });
    _trackSub = _player.stream.track.listen((track) {
      if (!mounted) return;
      setState(() {
        _activeAudio = track.audio;
        _activeSubtitle = track.subtitle;
      });
    });

    await _configureMpvProperties();
    await _player.setRate(_rate);
    await _session.run(ticket, () => _openCurrentMedia(ticket, serverTicks: widget.initialPositionTicks));
  }

  Future<void> _openCurrentMedia(int ticket, {int serverTicks = 0}) async {
    if (!mounted || !_session.isCurrent(ticket)) return;
    try {
      setState(() {
        _chapters = const [];
        _sliderPreview = null;
        _cancelNext = false;
        _error = null;
        _initialLoading = true;
        _hasFirstFrame = false;
        _autoPickedSub = false;
        _buffered = Duration.zero;
        _position = Duration.zero;
        _duration = Duration.zero;
        _loadStartedAt = DateTime.now();
      });
      unawaited(_loadChapters());
      final prefs = await SharedPreferences.getInstance();
      final savedSec = prefs.getInt(_resumeKey) ?? prefs.getInt('ir_emby_pos_$_curItemId') ?? 0;
      final seconds = await _resolveStart(serverTicks, savedSec);
      if (!mounted || !_session.isCurrent(ticket)) return;
      final start = Duration(seconds: seconds);
      await _player.open(
        Media(_curStreamUrl, start: start.inSeconds >= 5 ? start : null),
        play: _session.wantsPlayback,
      );
      if (!mounted || !_session.isCurrent(ticket)) return;
      if (!_session.wantsPlayback) await _player.pause();
      await _applySubtitleProperties();
    } catch (_) {
      if (mounted && _session.isCurrent(ticket)) setState(() => _error = '播放初始化失败，请检查片源或重试。');
    }
  }

  Future<void> _switchEpisode(EmbyMediaItem ep) async {
    final ticket = _session.invalidate();
    _session.wantsPlayback = true;
    _retryTimer?.cancel(); _stallTimer?.cancel(); _retryCount = 0;
    await _session.run(ticket, () async {
    if (!mounted) return;
    _flushWatch();
    await _saveProgress(stopped: true);
    if (!mounted || !_session.isCurrent(ticket)) return;
    _restoredAudio = false; _restoredSubtitle = false;
    final url = EmbyService.streamUrl(
      serverUrl: widget.settings.embyServerUrl,
      apiKey: widget.settings.embyApiKey,
      itemId: ep.id,
    );
    final src = ep.primarySource;
    setState(() {
      _curItemId = ep.id;
      _curTitle = ep.episodeCode.isNotEmpty ? '${ep.episodeCode} · ${ep.name}' : ep.name;
      _curEpNum = ep.indexNumber > 0 ? ep.indexNumber : null;
      _curStreamUrl = url;
      _curMediaSourceId = src?.id ?? '';
      _curSpecBadges = src?.specBadges ?? const [];
      _curEmbySubStreams = (src?.streams ?? const []).where((st) => st.type == 'Subtitle').toList();
      _comments = const [];
      _autoPickedSub = false;
      _preloadedNextId = null;
      _lastReportedSec = -1;
    });
    await _openCurrentMedia(ticket, serverTicks: ep.playbackPositionTicks);
    if (mounted && _session.isCurrent(ticket)) _loadDanmakuAuto();
    });
  }

  Future<void> _playNextEpisode() async {
    if (widget.episodesQueue.isEmpty) return;
    final idx = widget.episodesQueue.indexWhere((e) => e.id == _curItemId);
    if (idx >= 0 && idx + 1 < widget.episodesQueue.length) {
      await _switchEpisode(widget.episodesQueue[idx + 1]);
    }
  }

  Future<void> _loadDanmakuAuto() async {
    final query = (widget.seriesName?.trim().isNotEmpty ?? false)
        ? widget.seriesName!.trim()
        : _curTitle.trim();
    if (query.isEmpty) return;

    setState(() {
      _danmakuLoading = true;
      _danmakuHint = null;
    });

    try {
      final hits = await DandanplayService.searchEpisodes(
        anime: query,
        episodeNumber: _curEpNum,
        appId: widget.settings.dandanAppId,
        appSecret: widget.settings.dandanAppSecret,
      );
      if (hits.isEmpty) {
        if (mounted) setState(() => _danmakuHint = '未自动匹配到弹幕，可点弹幕图标手动搜索');
        return;
      }
      final list = await DandanplayService.fetchComments(
        episodeId: hits.first.episodeId,
        appId: widget.settings.dandanAppId,
        appSecret: widget.settings.dandanAppSecret,
      );
      if (!mounted) return;
      setState(() {
        _comments = list;
        _danmakuHint = '已加载 ${list.length} 条弹幕';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _danmakuHint = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _danmakuLoading = false);
    }
  }

  void _reportProgressToEmby({required bool isPaused, bool stopped = false}) {
    final s = widget.settings;
    if (!s.hasEmbyConfig || _curItemId.startsWith('direct_') || _position <= Duration.zero) return;
    final ticks = _position.inMicroseconds * 10;
    final server = s.embyServerUrl, key = s.embyApiKey, user = s.embyUserId, item = _curItemId;
    final write = _progressWrites.then((_) async {
      await PlaybackProgressStore.instance.record(server: server, user: user, item: item,
        ticks: ticks, paused: isPaused, stopped: stopped);
      unawaited(PlaybackProgressStore.instance.flush(server: server, user: user, apiKey: key)
        .catchError((Object _) {}));
    });
    _progressWrites = write.catchError((Object _) {});
  }

  Future<void> _saveProgress({bool stopped = false}) async {
    if (_position.inSeconds < 5) return;
    final key = _resumeKey, legacyKey = _legacyResumeKey;
    final position = _position;
    final duration = _duration;
    _reportProgressToEmby(isPaused: true, stopped: stopped);
    await _persistPosition(key, position, duration, legacyKey: legacyKey);
  }

  Future<void> _persistPosition(String key, Duration position, Duration duration, {required String legacyKey}) {
    final updated = DateTime.now().millisecondsSinceEpoch;
    final write = _positionWrites.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      if (duration.inSeconds > 0 && position.inSeconds >= duration.inSeconds - 15) {
        await prefs.remove(key);
        await prefs.remove(key + '_updated');
      } else {
        await prefs.setInt(key, position.inSeconds);
        await prefs.setInt(key + '_updated', updated);
      }
      await prefs.remove(legacyKey);
      await prefs.remove(legacyKey + '_updated');
    });
    _positionWrites = write.catchError((Object _) {});
    return write;
  }

  void _flashHud(IconData icon, String text, {Duration duration = const Duration(milliseconds: 850)}) {
    _hudHideTimer?.cancel();
    setState(() {
      _hudBadgeIcon = icon;
      _hudBadgeText = text;
    });
    _hudHideTimer = Timer(duration, () {
      if (mounted && _gestureMode == _GestureMode.none) {
        setState(() {
          _hudBadgeIcon = null;
          _hudBadgeText = null;
        });
      }
    });
  }

  Future<void> _seekBy(int deltaSeconds) async {
    final target = _position + Duration(seconds: deltaSeconds);
    final clamped = target < Duration.zero
        ? Duration.zero
        : (_duration > Duration.zero && target > _duration ? _duration : target);
    await _player.seek(clamped);
    HapticFeedback.selectionClick();
    _flashHud(
      deltaSeconds >= 0 ? Icons.fast_forward_rounded : Icons.fast_rewind_rounded,
      deltaSeconds >= 0 ? '快进 ${deltaSeconds}s' : '快退 ${-deltaSeconds}s',
    );
  }

  Widget _seekPreviewCard(Duration position) {
    final chapter = _chapterAt(position);
    return LiquidGlassBox(
      borderRadius: BorderRadius.circular(16), blur: 12,
      tint: const Color(0xCC111522),
      child: SizedBox(width: 150, child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (chapter?.imageUrl != null)
          ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: AspectRatio(aspectRatio: 16 / 9, child: Image.network(chapter!.imageUrl!, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF202438))))),
        Padding(padding: const EdgeInsets.all(8), child: Column(children: [
          Text(_fmt(position), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          if (chapter != null) Text(chapter.name, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 11)),
        ])),
      ])),
    );
  }

  Future<void> _saveViewingEntry({required bool journal}) async {
    final wasPlaying = _playing;
    final position = _position;
    final itemId = _curItemId, title = _curTitle, series = widget.seriesName ?? _curTitle;
    final directUrl = itemId.startsWith('direct_') ? _curStreamUrl : '';
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    await _player.pause();
    List<int>? frame;
    if (!journal) {
      try { frame = await _player.screenshot(); } catch (_) {}
    }
    if (!mounted) return;
    final controller = TextEditingController();
    var rating = 0;
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) => AlertDialog(
        title: Text(journal ? '写观影手账' : '保存镜头书签'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$title · ${_fmt(position)}'),
            if (journal) Row(children: [for (var i = 1; i <= 5; i++) IconButton(
              tooltip: '$i 星', onPressed: () => update(() => rating = i),
              icon: Icon(i <= rating ? Icons.star_rounded : Icons.star_border_rounded, color: Colors.amber),
            )]),
            TextField(controller: controller, maxLines: 3, decoration: const InputDecoration(hintText: '写下此刻的感想…')),
            if (!journal && frame == null) const Padding(padding: EdgeInsets.only(top: 8), child: Text('当前画面无法截图，将保存时间点。')),
            if (directUrl.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 8), child: Text('直链地址将保存在本机，可能包含访问令牌。')),
          ])),
        actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('保存'))],
      ),
    ));
    final note = controller.text.trim();
    controller.dispose();
    if (!mounted) return;
    if (confirmed == true) {
      try {
        var imagePath = '';
        if (frame != null && frame.isNotEmpty) {
          final dir = await getApplicationDocumentsDirectory();
          final folder = Directory('${dir.path}/viewing_frames');
          await folder.create(recursive: true);
          imagePath = '${folder.path}/$id.jpg';
          await File(imagePath).writeAsBytes(frame, flush: true);
        }
        await ViewingStore.instance.add(ViewingEntry(id: id, itemId: itemId, title: title, series: series,
          kind: journal ? 'journal' : 'bookmark', createdAt: DateTime.now(), positionMs: position.inMilliseconds,
          note: note, rating: rating, imagePath: imagePath, directUrl: directUrl));
        if (mounted) _flashHud(Icons.bookmark_added_rounded, journal ? '手账已保存' : '书签已保存');
      } catch (_) {
        if (mounted) _flashHud(Icons.error_outline_rounded, '保存失败');
      }
    }
    if (mounted && wasPlaying) await _player.play();
  }

  Future<void> _compareQuality() async {
    final wasPlaying = _playing;
    await _player.pause();
    try {
      await _setMpv('glsl-shaders', '');
      await Future<void>.delayed(const Duration(milliseconds: 250));
      final frame = await _player.screenshot();
      if (frame == null) throw StateError('截图不可用');
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => QualityComparePage(
        frame: Uint8List.fromList(frame), initialTier: _srTier)));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('无法获取当前画面')));
    } finally {
      await _applyVideoEnhancements();
      if (wasPlaying && mounted) await _player.play();
    }
  }

  Future<void> _showPlaybackSettings() async {
    final choice = await showModalBottomSheet<int>(context: context, backgroundColor: Colors.transparent,
      isScrollControlled: true, builder: (ctx) => SafeArea(child: Padding(
        padding: const EdgeInsets.all(12), child: LiquidGlassBox(
          borderRadius: BorderRadius.circular(24), tint: const Color(0xE0181C2E), blur: 16,
          child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Padding(padding: EdgeInsets.all(14), child: Text('播放设置',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700))),
            for (final item in [
              (Icons.subtitles_rounded, '字幕与样式'), (Icons.audiotrack_rounded, '音频轨道'),
              (Icons.auto_awesome_rounded, '画面锐化'), (Icons.forum_rounded, '弹幕'),
              (Icons.bookmark_outline_rounded, '镜头书签'), (Icons.edit_note_rounded, '观影手账'),
              (Icons.compare_rounded, '同帧画质对比'), (Icons.monitor_heart_outlined, '播放诊断'),
              (Icons.manage_search_rounded, '字幕片段搜索'),
              (Icons.tune_rounded, '画质预设'), (Icons.hdr_on_rounded, 'HDR 输出检测'),
              if (Platform.isAndroid) (Icons.hdr_on_rounded, '原生 HDR 播放'),
            ]) ListTile(leading: Icon(item.$1, color: Colors.white70),
              title: Text(item.$2, style: const TextStyle(color: Colors.white)),
              trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white54),
              onTap: () => Navigator.of(ctx).pop(
                item.$2 == '字幕与样式' ? 0 : item.$2 == '音频轨道' ? 1 :
                item.$2 == '画面锐化' ? 2 : item.$2 == '弹幕' ? 3 : item.$2 == '镜头书签' ? 5 :
                item.$2 == '观影手账' ? 6 : item.$2 == '同帧画质对比' ? 7 : item.$2 == '播放诊断' ? 8 :
                item.$2 == '字幕片段搜索' ? 9 : item.$2 == '画质预设' ? 10 : item.$2 == 'HDR 输出检测' ? 11 : 4)),
          ])),
        ),
      )));
    if (!mounted) return;
    switch (choice) {
      case 0: _showSubtitleSheet(); break;
      case 1: _showAudioSheet(); break;
      case 2: _showSuperResSheet(); break;
      case 3: _showDanmakuSheet(); break;
      case 4: await _openNativeHdr(); break;
      case 5: await _saveViewingEntry(journal: false); break;
      case 6: await _saveViewingEntry(journal: true); break;
      case 7: await _compareQuality(); break;
      case 8: await _showDiagnostics(); break;
      case 9:
        final time = await Navigator.of(context).push<Duration>(MaterialPageRoute<Duration>(
          builder: (_) => SubtitleSearchPage(itemId: _curItemId, title: _curTitle)));
        if (time != null && mounted) await _player.seek(time);
        break;
      case 10: await _choosePreset(); break;
      case 11: await _showHdrDiagnostics(); break;
    }
  }

  Future<void> _showDiagnostics() async {
    final report = [
      '设备 ' + Platform.operatingSystem + ' ' + Platform.operatingSystemVersion,
      '播放器 libmpv · ' + (_playing ? '播放中' : '已暂停'),
      '缓冲 ' + (_buffering ? '是' : '否'),
      '位置 ' + _fmt(_position) + ' / ' + _fmt(_duration),
      '速度 ' + _rate.toString() + '× · 锐化 ' + AppSettings.animeSrLabelFor(_srTier),
      '片源标记 ' + widget.specBadges.join(' / '),
      '显示器 HDR 输出状态需要设备和系统确认',
    ].join('\n');
    if (!mounted) return;
    await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('播放诊断'), content: SingleChildScrollView(child: Text(report)),
      actions: [TextButton(onPressed: () async {
        await Clipboard.setData(ClipboardData(text: report));
        if (ctx.mounted) Navigator.pop(ctx);
      }, child: const Text('复制报告')), TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭'))],
    ));
  }

  Future<void> _showHdrDiagnostics() async {
    final display = await SystemPlayback.display();
    final platform = _player.platform;
    final values = <String, String>{};
    if (platform is NativePlayer) {
      for (final key in ['video-codec', 'hwdec-current', 'video-params/gamma', 'video-params/primaries',
        'video-out-params/gamma', 'current-vo']) {
        try { values[key] = await platform.getProperty(key).timeout(const Duration(seconds: 2)); } catch (_) {}
      }
    }
    String hdrTypes(dynamic raw) {
      if (raw is! List) return '未知';
      final names = {1: 'Dolby Vision', 2: 'HDR10', 3: 'HLG', 4: 'HDR10+'};
      return raw.isEmpty ? '未报告 HDR 支持' : raw.map((v) => names[v] ?? v.toString()).join(' / ');
    }
    if (!mounted) return;
    await showDialog<void>(context: context, builder: (ctx) => AlertDialog(title: const Text('HDR 输出检测'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('片源标记：' + (_curSpecBadges.isEmpty ? '未知' : _curSpecBadges.join(' / '))),
        Text('显示设备：' + hdrTypes(display['supported'])),
        Text('当前显示模式：' + hdrTypes(display['mode'])),
        for (final e in values.entries) Text(e.key + '：' + e.value),
        const SizedBox(height: 12), const Text('播放器参数和设备能力无法确认屏幕实际发光模式。可使用原生 HDR 播放并查看设备提示。'),
      ])), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
        if (Platform.isAndroid) FilledButton(onPressed: () { Navigator.pop(ctx); _openNativeHdr(); }, child: const Text('原生播放'))],
    ));
  }

  Future<void> _cycleSpeed() async {
    const speeds = [0.75, 1.0, 1.25, 1.5, 2.0];
    final idx = speeds.indexOf(_rate);
    final next = speeds[(idx + 1) % speeds.length];
    await _player.setRate(next);
    if (mounted) setState(() => _rate = next);
    await _savePlaybackPrefs();
  }

  Future<void> _takeScreenshot() async {
    try {
      final bytes = await _player.screenshot();
      if (!mounted) return;
      if (bytes != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('已捕获当前画面截图'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('当前后端不支持截图'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String _trackLabel({required String id, String? title, String? language}) {
    if (id == 'no') return '关闭字幕';
    if (id == 'auto') return '自动选择';
    final parts = <String>[];
    if (title != null && title.trim().isNotEmpty) parts.add(title.trim());
    if (language != null && language.trim().isNotEmpty) parts.add(language.trim().toUpperCase());
    return parts.isNotEmpty ? parts.join(' · ') : '轨道 $id';
  }

  void _showEpisodesSheet() {
    if (widget.episodesQueue.isEmpty) return;
    final seasons = groupEpisodesBySeason(widget.episodesQueue);
    final current = widget.episodesQueue.where((e) => e.id == _curItemId);
    var selectedSeason = current.isNotEmpty ? current.first.parentIndexNumber : seasons.keys.first;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(builder: (ctx, update) => _GlassSheetContainer(
        title: '选集',
        child: ListView(
          shrinkWrap: true,
          children: [
            DropdownButton<int>(
              value: selectedSeason,
              dropdownColor: const Color(0xFF202239),
              style: const TextStyle(color: Colors.white),
              items: [
                for (final season in seasons.keys)
                  DropdownMenuItem(value: season, child: Text(seasonLabel(season))),
              ],
              onChanged: (value) {
                if (value != null) update(() => selectedSeason = value);
              },
            ),
            for (final ep in seasons[selectedSeason]!)
              ListTile(
              title: Text(
                '${ep.episodeCode} · ${ep.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: ep.id == _curItemId ? const Color(0xFFA394FF) : Colors.white,
                  fontWeight: ep.id == _curItemId ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
              trailing: ep.id == _curItemId ? const Icon(Icons.equalizer_rounded, color: Color(0xFFA394FF)) : null,
              onTap: () {
                Navigator.of(ctx).pop();
                if (ep.id != _curItemId) _switchEpisode(ep);
              },
            ),
          ],
        ),
      )),
    );
  }

  void _showAudioSheet() {
    final tracks = _audioTracks.isNotEmpty ? _audioTracks : [AudioTrack.auto()];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _GlassSheetContainer(
        title: '音频轨道（共 ${tracks.length} 条）',
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: tracks.length,
          separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.white12),
          itemBuilder: (_, i) {
            final t = tracks[i];
            final selected = _activeAudio?.id == t.id;
            return ListTile(
              leading: Icon(
                Icons.graphic_eq_rounded,
                size: 18,
                color: selected ? const Color(0xFFA394FF) : Colors.white54,
              ),
              title: Text(
                _trackLabel(id: t.id, title: t.title, language: t.language),
                style: TextStyle(
                  color: selected ? const Color(0xFFA394FF) : Colors.white,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
              trailing: selected ? const Icon(Icons.check_rounded, color: Color(0xFFA394FF)) : null,
              onTap: () async {
                await _player.setAudioTrack(t);
                _playPrefs['audio'] = _trackKey(t.id, t.title, t.language);
                await _savePlaybackPrefs();
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
            );
          },
        ),
      ),
    );
  }

  void _showSubtitleSheet() {
    final tracks = <SubtitleTrack>[
      SubtitleTrack.no(),
      ..._subtitleTracks.where((t) => t.id != 'no'),
    ];
    int subTab = 0; // 0=轨道, 1=样式
    final s = widget.settings;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => _GlassSheetContainer(
          title: '字幕与样式（已去除黑底）',
          trailing: SegmentedButton<int>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            segments: const [
              ButtonSegment(value: 0, label: Text('轨道', style: TextStyle(fontSize: 11.5))),
              ButtonSegment(value: 1, label: Text('样式', style: TextStyle(fontSize: 11.5))),
            ],
            selected: {subTab},
            onSelectionChanged: (v) => setSheet(() => subTab = v.first),
          ),
          child: subTab == 0
              ? ListView(
                  shrinkWrap: true,
                  children: [
                    for (int i = 0; i < tracks.length; i++) ...[
                      if (i > 0) const Divider(height: 1, color: Colors.white12),
                      Builder(
                        builder: (_) {
                          final t = tracks[i];
                          final selected = _activeSubtitle?.id == t.id;
                          return ListTile(
                            dense: true,
                            leading: Icon(
                              t.id == 'no' ? Icons.subtitles_off_rounded : Icons.subtitles_rounded,
                              size: 18,
                              color: selected ? const Color(0xFFA394FF) : Colors.white54,
                            ),
                            title: Text(
                              _trackLabel(id: t.id, title: t.title, language: t.language),
                              style: TextStyle(
                                color: selected ? const Color(0xFFA394FF) : Colors.white,
                                fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                              ),
                            ),
                            trailing: selected ? const Icon(Icons.check_rounded, color: Color(0xFFA394FF)) : null,
                            onTap: () async {
                              _autoPickedSub = true;
                              await _player.setSubtitleTrack(t);
                              _playPrefs['subtitle'] = _trackKey(t.id, t.title, t.language);
                              await _savePlaybackPrefs();
                              await _applySubtitleProperties();
                              if (ctx.mounted) Navigator.of(ctx).pop();
                            },
                          );
                        },
                      ),
                    ],
                    if (_curEmbySubStreams.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Text(
                          'Emby 服务端直链字幕（内封不显示时点此强拉）',
                          style: TextStyle(color: Color(0xFF60A5FA), fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ),
                      for (final st in _curEmbySubStreams)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.cloud_download_rounded, size: 18, color: Color(0xFF60A5FA)),
                          title: Text(
                            st.displayTitle.isNotEmpty
                                ? st.displayTitle
                                : '${st.language.isNotEmpty ? st.language : '未知语言'} · ${st.codec}',
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                          ),
                          subtitle: Text(
                            '${st.codec}${st.isExternal ? ' · 外挂' : ' · 内封转直链'}',
                            style: const TextStyle(color: Colors.white54, fontSize: 11),
                          ),
                          onTap: () async {
                            final subUrl = EmbyService.subtitleStreamUrl(
                              serverUrl: widget.settings.embyServerUrl,
                              apiKey: widget.settings.embyApiKey,
                              itemId: _curItemId,
                              mediaSourceId: _curMediaSourceId,
                              streamIndex: st.index,
                              codec: st.codec,
                            );
                            _autoPickedSub = true;
                            await _player.setSubtitleTrack(
                              SubtitleTrack.uri(
                                subUrl,
                                title: st.displayTitle,
                                language: st.language,
                              ),
                            );
                            _playPrefs['subtitle'] = _trackKey('', st.displayTitle, st.language);
                            await _savePlaybackPrefs();
                            await _applySubtitleProperties();
                            if (ctx.mounted) Navigator.of(ctx).pop();
                          },
                        ),
                    ],
                  ],
                )
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _SubSliderRow(
                        label: '字体大小',
                        valueText: '${s.subFontSize.round()}',
                        value: s.subFontSize,
                        min: 24,
                        max: 72,
                        onChanged: (v) async {
                          await s.setSubFontSize(v);
                          await _applySubtitleProperties();
                          setSheet(() {});
                        },
                      ),
                      _SubSliderRow(
                        label: '描边粗细',
                        valueText: s.subBorderSize.toStringAsFixed(1),
                        value: s.subBorderSize,
                        min: 0,
                        max: 6,
                        onChanged: (v) async {
                          await s.setSubBorderSize(v);
                          await _applySubtitleProperties();
                          setSheet(() {});
                        },
                      ),
                      _SubSliderRow(
                        label: '阴影偏移',
                        valueText: s.subShadowOffset.toStringAsFixed(1),
                        value: s.subShadowOffset,
                        min: 0,
                        max: 4,
                        onChanged: (v) async {
                          await s.setSubShadowOffset(v);
                          await _applySubtitleProperties();
                          setSheet(() {});
                        },
                      ),
                      _SubSliderRow(
                        label: '垂直位置',
                        valueText: '${s.subPos.round()}%',
                        value: s.subPos,
                        min: 60,
                        max: 100,
                        onChanged: (v) async {
                          await s.setSubPos(v);
                          await _applySubtitleProperties();
                          setSheet(() {});
                        },
                      ),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('覆盖 ASS 原生样式', style: TextStyle(color: Colors.white, fontSize: 13.5)),
                        subtitle: const Text('开启后强制套用上方字号、描边与位置', style: TextStyle(color: Colors.white54, fontSize: 11.5)),
                        value: s.subOverrideAss,
                        onChanged: (v) async {
                          await s.setSubOverrideAss(v);
                          await _applySubtitleProperties();
                          setSheet(() {});
                        },
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: () async {
                            await s.resetSubtitleStyle();
                            await _applySubtitleProperties();
                            setSheet(() {});
                          },
                          icon: const Icon(Icons.restore_rounded, size: 16),
                          label: const Text('恢复默认'),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  void _showSuperResSheet() {
    setState(() => _showEnhancePanel = !_showEnhancePanel);
  }

  void _showDanmakuSheet() {
    final searchCtrl = TextEditingController(
      text: (widget.seriesName?.trim().isNotEmpty ?? false) ? widget.seriesName!.trim() : _curTitle,
    );
    List<DandanEpisodeHit> hits = const [];
    bool searching = false;
    String? err = _danmakuHint;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: _GlassSheetContainer(
            title: '弹弹Play 弹幕',
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('显示弹幕', style: TextStyle(color: Colors.white, fontSize: 14.5)),
                  subtitle: Text(
                    _comments.isEmpty ? '当前未加载弹幕' : '已加载 ${_comments.length} 条弹幕',
                    style: const TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                  value: _danmakuEnabled,
                  onChanged: (v) {
                    setState(() => _danmakuEnabled = v);
                    setSheet(() {});
                    widget.settings.setDanmakuEnabled(v);
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: searchCtrl,
                        style: const TextStyle(color: Colors.white, fontSize: 13.5),
                        decoration: InputDecoration(
                          hintText: '搜索番剧名称',
                          hintStyle: const TextStyle(color: Colors.white38),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.08),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: IrPalette.dark.accent,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: searching
                          ? null
                          : () async {
                              setSheet(() {
                                searching = true;
                                err = null;
                              });
                              try {
                                final res = await DandanplayService.searchEpisodes(
                                  anime: searchCtrl.text,
                                  episodeNumber: _curEpNum,
                                  appId: widget.settings.dandanAppId,
                                  appSecret: widget.settings.dandanAppSecret,
                                );
                                setSheet(() => hits = res);
                                if (res.isEmpty) setSheet(() => err = '未搜索到匹配剧集');
                              } catch (e) {
                                setSheet(() => err = e.toString().replaceFirst('Exception: ', ''));
                              } finally {
                                setSheet(() => searching = false);
                              }
                            },
                      child: Text(searching ? '搜索中' : '搜索'),
                    ),
                  ],
                ),
                if (err != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(err!, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                  ),
                ],
                if (hits.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 200),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: hits.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.white12),
                      itemBuilder: (_, i) {
                        final h = hits[i];
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(h.animeTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 13.5)),
                          subtitle: Text(h.episodeTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                          trailing: const Icon(Icons.download_done_rounded, color: Color(0xFFA394FF), size: 18),
                          onTap: () async {
                            setSheet(() {
                              searching = true;
                              err = '加载弹幕中…';
                            });
                            try {
                              final list = await DandanplayService.fetchComments(
                                episodeId: h.episodeId,
                                appId: widget.settings.dandanAppId,
                                appSecret: widget.settings.dandanAppSecret,
                              );
                              if (!mounted) return;
                              setState(() {
                                _comments = list;
                                _danmakuEnabled = true;
                                _danmakuHint = '已加载 ${list.length} 条弹幕';
                              });
                              if (ctx.mounted) Navigator.of(ctx).pop();
                            } catch (e) {
                              setSheet(() {
                                searching = false;
                                err = e.toString().replaceFirst('Exception: ', '');
                              });
                            }
                          },
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _fmt(Duration d) {
    final total = d.inSeconds;
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  @override
  void dispose() {
    _closing = true;
    _session.invalidate();
    _stallTimer?.cancel(); _retryTimer?.cancel();
    unawaited(SystemPlayback.stop());
    _flushWatch();
    _watchTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _saveProgress(stopped: true);
    _hudHideTimer?.cancel();
    _loadAnim.dispose();
    _posSub?.cancel();
    _completedSub?.cancel();
    _bufSub?.cancel();
    _tracksSub?.cancel();
    _trackSub?.cancel();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maxMs = _duration.inMilliseconds > 0 ? _duration.inMilliseconds.toDouble() : 1.0;
    final curMs = _position.inMilliseconds.clamp(0, maxMs.toInt()).toDouble();
    final logoTitle = (widget.seriesName?.trim().isNotEmpty ?? false) ? widget.seriesName!.trim() : _curTitle;
    final resBadge = _curSpecBadges.isNotEmpty ? _curSpecBadges.first : '';
    final rangeBadge = _curSpecBadges.where((b) => const ['HDR', 'HLG', 'Dolby Vision', 'SDR'].contains(b)).firstOrNull;
    final screenW = MediaQuery.of(context).size.width;
    final sideVisible = screenW >= 850 && _sidePanel != 0;

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _showControls = !_showControls),
        onDoubleTapDown: (d) {
          if (_locked || _initialLoading) return;
          final x = d.localPosition.dx;
          if (x < screenW * 0.33) {
            _seekBy(-10);
          } else if (x > screenW * 0.67) {
            _seekBy(10);
          } else {
            _togglePlayback();
            HapticFeedback.lightImpact();
            _flashHud(
              _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              _playing ? '已暂停' : '继续播放',
            );
          }
        },
        onLongPressStart: (_) {
          if (_locked || _initialLoading || !_playing) return;
          _savedRateBeforeHold = _rate;
          _player.setRate(2.0);
          HapticFeedback.mediumImpact();
          setState(() {
            _rate = 2.0;
            _hudBadgeIcon = Icons.fast_forward_rounded;
            _hudBadgeText = '倍速播放 2.0x';
          });
        },
        onLongPressEnd: (_) {
          if (_savedRateBeforeHold == null) return;
          final restore = _savedRateBeforeHold!;
          _savedRateBeforeHold = null;
          _player.setRate(restore);
          setState(() {
            _rate = restore;
            _hudBadgeIcon = null;
            _hudBadgeText = null;
          });
        },
        onHorizontalDragStart: (d) {
          if (_locked || _initialLoading || _duration <= Duration.zero) return;
          _dragStartX = d.localPosition.dx;
          _dragBase = _position;
          _seekPreview = _position;
          setState(() => _gestureMode = _GestureMode.seek);
        },
        onHorizontalDragUpdate: (d) {
          if (_gestureMode != _GestureMode.seek) return;
          final dx = d.localPosition.dx - _dragStartX;
          final deltaSec = (dx / 6.0).round(); // 每 6px 约 1 秒
          final target = _dragBase + Duration(seconds: deltaSec);
          final clamped = target < Duration.zero
              ? Duration.zero
              : (target > _duration ? _duration : target);
          setState(() {
            _seekPreview = clamped;
            _hudBadgeIcon = deltaSec >= 0 ? Icons.fast_forward_rounded : Icons.fast_rewind_rounded;
            _hudBadgeText = '${deltaSec >= 0 ? '+' : ''}${deltaSec}s  ·  ${_fmt(clamped)} / ${_fmt(_duration)}';
          });
        },
        onHorizontalDragEnd: (_) {
          if (_gestureMode != _GestureMode.seek) return;
          _player.seek(_seekPreview);
          setState(() {
            _gestureMode = _GestureMode.none;
            _hudBadgeIcon = null;
            _hudBadgeText = null;
          });
        },
        onVerticalDragStart: (d) {
          if (_locked || _initialLoading) return;
          _dragStartX = d.localPosition.dx;
          _dragStartY = d.localPosition.dy;
          final isLeft = _dragStartX < screenW * 0.5;
          setState(() => _gestureMode = isLeft ? _GestureMode.brightness : _GestureMode.volume);
        },
        onVerticalDragUpdate: (d) {
          if (_gestureMode != _GestureMode.brightness && _gestureMode != _GestureMode.volume) return;
          final dy = _dragStartY - d.localPosition.dy;
          _dragStartY = d.localPosition.dy;
          if (_gestureMode == _GestureMode.brightness) {
            final next = (_brightness + dy / 220.0).clamp(0.2, 1.0);
            setState(() {
              _brightness = next;
              _hudBadgeIcon = Icons.brightness_6_rounded;
              _hudBadgeText = '亮度 ${(next * 100).round()}%';
            });
          } else {
            final next = (_volume + dy / 2.2).clamp(0.0, 100.0);
            _volume = next;
            _player.setVolume(next);
            setState(() {
              _hudBadgeIcon = next <= 0 ? Icons.volume_off_rounded : Icons.volume_up_rounded;
              _hudBadgeText = '音量 ${next.round()}%';
            });
          }
        },
        onVerticalDragEnd: (_) {
          if (_gestureMode != _GestureMode.brightness && _gestureMode != _GestureMode.volume) return;
          setState(() {
            _gestureMode = _GestureMode.none;
            _hudBadgeIcon = null;
            _hudBadgeText = null;
          });
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Padding(padding: EdgeInsets.only(right: sideVisible ? 280 : 0), child: Center(
              child: Video(
                controller: _controller,
                fit: _fillScreen ? BoxFit.cover : BoxFit.contain,
                controls: NoVideoControls,
                // 关键修复：关闭 media_kit_video 自带的 Flutter 黑底字幕层，彻底消除与 libmpv 原生 ASS 字幕的双层重叠！
                subtitleViewConfiguration: const SubtitleViewConfiguration(visible: false),
              ),
            )),
            // 亮度调节遮罩层
            if (_brightness < 0.99)
              IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: (1.0 - _brightness) * 0.85),
                ),
              ),
            // 弹幕层
            Positioned.fill(
              child: ListenableBuilder(
                listenable: widget.settings,
                builder: (_, __) => DanmakuOverlay(
                  comments: _comments,
                  position: _position,
                  enabled: _danmakuEnabled,
                  opacity: widget.settings.danmakuOpacity,
                  fontScale: widget.settings.danmakuFontScale,
                ),
              ),
            ),
            // 手势液态玻璃 HUD 浮层（倍速提示放在左上角避免遮挡画面中央）
            if (_hudBadgeText != null)
              (_savedRateBeforeHold != null || _hudBadgeText!.startsWith('倍速播放'))
                  ? SafeArea(
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(18, 14, 0, 0),
                          child: IgnorePointer(
                            child: LiquidGlassBox(
                              borderRadius: BorderRadius.circular(999),
                              blur: 22,
                              tint: const Color(0x99121626),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_hudBadgeIcon != null) ...[
                                    Icon(_hudBadgeIcon, color: Colors.white, size: 17),
                                    const SizedBox(width: 6),
                                  ],
                                  Text(
                                    _hudBadgeText!,
                                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                  : Center(
                      child: IgnorePointer(
                        child: LiquidGlassBox(
                          borderRadius: BorderRadius.circular(999),
                          blur: 22,
                          tint: const Color(0x88121626),
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_hudBadgeIcon != null) ...[
                                Icon(_hudBadgeIcon, color: Colors.white, size: 19),
                                const SizedBox(width: 8),
                              ],
                              Text(
                                _hudBadgeText!,
                                style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
            // 图 5：视频加载界面（呼吸动效 Logo + 集标题 + 细长流光进度条 + 平滑淡出）
            IgnorePointer(
              ignoring: !_initialLoading || _error != null,
              child: AnimatedOpacity(
                opacity: (_initialLoading && _error == null) ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 360),
                curve: Curves.easeOut,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (widget.backdropUrl != null && widget.backdropUrl!.isNotEmpty)
                      Image.network(
                        widget.backdropUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const ColoredBox(color: Colors.black),
                      )
                    else
                      const ColoredBox(color: Color(0xFF0A0C14)),
                    Container(color: Colors.black.withValues(alpha: 0.56)),
                    SafeArea(
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              LiquidGlassCircleButton(
                                icon: Icons.arrow_back_ios_new_rounded,
                                onTap: () => Navigator.of(context).pop(),
                              ),
                              const Spacer(),
                              LiquidGlassBox(
                                borderRadius: BorderRadius.circular(999),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                child: Text(
                                  _buffering ? '缓冲中…' : '准备播放',
                                  style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedBuilder(
                            animation: _loadAnim,
                            builder: (_, child) {
                              final t = Curves.easeInOut.transform(_loadAnim.value);
                              return Opacity(
                                opacity: 0.72 + t * 0.28,
                                child: Transform.scale(scale: 0.96 + t * 0.06, child: child),
                              );
                            },
                            child: MediaLogoTitle(
                              tmdbApiKey: widget.settings.tmdbApiKey,
                              title: logoTitle,
                              fallbackLogoUrl: widget.fallbackLogoUrl,
                              preferMovie: widget.preferMovie,
                              maxHeight: 82,
                              maxWidth: 280,
                              alignment: Alignment.center,
                              fallbackStyle: const TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                shadows: [Shadow(color: Colors.black87, blurRadius: 16)],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _curTitle,
                            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 18),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: const SizedBox(
                              width: 132,
                              height: 3,
                              child: LinearProgressIndicator(
                                backgroundColor: Colors.white12,
                                valueColor: AlwaysStoppedAnimation(Color(0xFF60A5FA)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (!_initialLoading && _buffering && _error == null)
              const Center(
                child: CircularProgressIndicator(color: Color(0xFFA394FF)),
              ),
            if (_error != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 14)),
                    if (_networkStream) TextButton(onPressed: _manualRetry, child: const Text('重新连接')),
                  ]),
                ),
              ),
            if (_retryCount > 0 && _error == null)
              Positioned(top: 12, left: 0, right: 0, child: Center(child: Material(
                color: const Color(0xDD171C2B), borderRadius: BorderRadius.circular(16),
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Text('网络恢复中 · 第 ' + _retryCount.toString() + ' 次尝试',
                    style: const TextStyle(color: Colors.white, fontSize: 12))),
              ))),
            if (!_showControls && !_locked && _playing && !_cancelNext && _nextEpisode != null &&
                _duration > Duration.zero && _duration - _position <= const Duration(seconds: 10) && _position < _duration)
              Positioned(right: 20, bottom: 20, child: SafeArea(child: LiquidGlassBox(
                borderRadius: BorderRadius.circular(18), blur: 12, tint: const Color(0xD0181C2E),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('下一集 · ${(_duration - _position).inSeconds + 1} 秒后播放',
                    style: const TextStyle(color: Colors.white, fontSize: 12)),
                  IconButton(tooltip: '立即播放下一集', onPressed: _playNextEpisode,
                    icon: const Icon(Icons.skip_next_rounded, color: Colors.white)),
                  IconButton(tooltip: '取消连播', onPressed: () => setState(() => _cancelNext = true),
                    icon: const Icon(Icons.close_rounded, color: Colors.white70)),
                ]),
              ))),
            // 图 6：全套播放控制界面
            if (_showControls && !_initialLoading)
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xB8000000),
                      Colors.transparent,
                      Colors.transparent,
                      Color(0xDB000000),
                    ],
                  ),
                ),
                child: SafeArea(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                        child: Row(
                          children: [
                            LiquidGlassCircleButton(
                              icon: Icons.arrow_back_ios_new_rounded,
                              onTap: () => Navigator.of(context).pop(),
                            ),
                            if (!_locked && resBadge.isNotEmpty) ...[
                              const SizedBox(width: 10),
                              LiquidGlassBox(
                                borderRadius: BorderRadius.circular(7),
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                child: Text(
                                  resBadge,
                                  style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ],
                            if (!_locked && rangeBadge != null) ...[
                              const SizedBox(width: 6),
                              Text('$rangeBadge 源', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                            ],
                            const SizedBox(width: 10),
                            if (!_locked)
                              Flexible(
                                child: MediaLogoTitle(
                                  tmdbApiKey: widget.settings.tmdbApiKey,
                                  title: logoTitle,
                                  fallbackLogoUrl: widget.fallbackLogoUrl,
                                  preferMovie: widget.preferMovie,
                                  maxHeight: 36,
                                  maxWidth: 170,
                                  maxLines: 1,
                                  fallbackStyle: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            const Spacer(),
                            if (!_locked)
                              IconButton(tooltip: '保存镜头书签', icon: const Icon(Icons.bookmark_outline_rounded, color: Colors.white),
                                onPressed: () => _saveViewingEntry(journal: false)),
                            if (!_locked)
                              IconButton(
                                tooltip: '填充/适应',
                                icon: Icon(
                                  _fillScreen ? Icons.fit_screen_rounded : Icons.aspect_ratio_rounded,
                                  color: Colors.white,
                                  size: 21,
                                ),
                                onPressed: () { setState(() => _fillScreen = !_fillScreen); _savePlaybackPrefs(); },
                              ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Row(
                          children: [
                            LiquidGlassCircleButton(
                              icon: _locked ? Icons.lock_rounded : Icons.lock_open_rounded,
                              onTap: () => setState(() => _locked = !_locked),
                            ),
                            const Spacer(),
                            if (!_locked)
                              LiquidGlassCircleButton(
                                icon: Icons.camera_alt_outlined,
                                onTap: _takeScreenshot,
                              ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      if (!_locked)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.dns_rounded, color: Color(0xFF4ADE80), size: 14),
                                  const SizedBox(width: 5),
                                  Text(
                                    widget.serverLabel,
                                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      _curTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ),
                              if (_curSpecBadges.isNotEmpty) ...[
                                const SizedBox(height: 5),
                                Wrap(
                                  spacing: 5,
                                  runSpacing: 4,
                                  children: _curSpecBadges
                                      .take(8)
                                      .map(
                                        (b) => Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(5),
                                          ),
                                          child: Text(
                                            b,
                                            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Text(_fmt(_position), style: const TextStyle(color: Colors.white, fontSize: 11.5)),
                                  Expanded(
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        // 缓冲加载进度层（未缓冲 / 已缓冲）
                                        Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 22),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(999),
                                            child: LinearProgressIndicator(
                                              value: maxMs > 0
                                                  ? (_buffered.inMilliseconds / maxMs).clamp(0.0, 1.0)
                                                  : 0.0,
                                              minHeight: 3,
                                              backgroundColor: Colors.white12,
                                              valueColor: const AlwaysStoppedAnimation(Colors.white38),
                                            ),
                                          ),
                                        ),
                                        if (_chapters.isNotEmpty && _duration > Duration.zero)
                                          Positioned.fill(child: IgnorePointer(child: LayoutBuilder(builder: (_, constraints) {
                                            final width = (constraints.maxWidth - 44).clamp(0.0, double.infinity);
                                            return Stack(children: [
                                              for (final chapter in _chapters.skip(1))
                                                if (chapter.start < _duration)
                                                  Positioned(left: 22 + width * chapter.start.inMilliseconds / _duration.inMilliseconds,
                                                    top: (constraints.maxHeight - 7) / 2,
                                                    child: Container(width: 2, height: 7, color: Colors.white70)),
                                            ]);
                                          }))),
                                        SliderTheme(
                                          data: SliderTheme.of(context).copyWith(
                                            trackHeight: 3,
                                            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                                            activeTrackColor: Colors.white,
                                            inactiveTrackColor: Colors.transparent,
                                            thumbColor: Colors.white,
                                          ),
                                          child: Slider(
                                            value: (_sliderPreview?.inMilliseconds.toDouble() ?? curMs).clamp(0.0, maxMs).toDouble(),
                                            min: 0,
                                            max: maxMs,
                                            onChangeStart: (v) => setState(() => _sliderPreview = Duration(milliseconds: v.toInt())),
                                            onChanged: (v) => setState(() => _sliderPreview = Duration(milliseconds: v.toInt())),
                                            onChangeEnd: (v) {
                                              _player.seek(Duration(milliseconds: v.toInt()));
                                              setState(() => _sliderPreview = null);
                                            },
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(_fmt(_duration), style: const TextStyle(color: Colors.white, fontSize: 11.5)),
                                ],
                              ),
                              Row(
                                children: [
                                  IconButton(
                                    icon: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 28),
                                    onPressed: _togglePlayback,
                                  ),
                                  if (widget.episodesQueue.isNotEmpty)
                                    IconButton(
                                      icon: const Icon(Icons.skip_next_rounded, color: Colors.white, size: 24),
                                      onPressed: _playNextEpisode,
                                    ),
                                  IconButton(
                                    icon: const Icon(Icons.replay_10_rounded, color: Colors.white, size: 22),
                                    onPressed: () => _seekBy(-10),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.forward_10_rounded, color: Colors.white, size: 22),
                                    onPressed: () => _seekBy(10),
                                  ),
                                  const Spacer(),
                                  if (widget.episodesQueue.isNotEmpty)
                                    IconButton(
                                      tooltip: '选集',
                                      icon: const Icon(Icons.format_list_numbered_rounded, color: Colors.white, size: 21),
                                      onPressed: () => screenW >= 850 ? _openSideEpisodes() : _showEpisodesSheet(),
                                    ),
                                  IconButton(
                                    tooltip: '播放设置',
                                    icon: const Icon(Icons.tune_rounded, color: Colors.white),
                                    onPressed: () => screenW >= 850 ? setState(() => _sidePanel = _sidePanel == 2 ? 0 : 2) : _showPlaybackSettings(),
                                  ),
                                  TextButton(
                                    onPressed: _cycleSpeed,
                                    style: TextButton.styleFrom(
                                      minimumSize: Size.zero,
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    ),
                                    child: Text(
                                      '${_rate}x',
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            if (_sliderPreview != null || _gestureMode == _GestureMode.seek)
              Positioned(right: 24, bottom: 100, child: IgnorePointer(
                child: _seekPreviewCard(_sliderPreview ?? _seekPreview),
              )),
            // 画面增强悬浮面板
            if (_showEnhancePanel)
              Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(0, 12, 12, 12),
                    child: SizedBox(
                      width: 292,
                      child: LiquidGlassBox(
                        borderRadius: BorderRadius.circular(24),
                        blur: 30,
                        tint: const Color(0xD612151E),
                        padding: const EdgeInsets.fromLTRB(18, 14, 14, 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.auto_fix_high_rounded, color: Colors.white, size: 19),
                                const SizedBox(width: 8),
                                const Text(
                                  '画面增强',
                                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                                ),
                                const Spacer(),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 20),
                                  onPressed: () => setState(() => _showEnhancePanel = false),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Expanded(
                              child: SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _EnhanceDropdownRow(
                                      label: '线条锐化',
                                      valueLabel: AppSettings.animeSrLabelFor(_srTier),
                                      options: const [
                                        (0, '关闭'),
                                        (1, '轻度'),
                                        (2, '标准'),
                                        (3, '强'),
                                        (4, '极强'),
                                      ],
                                      selectedValue: _srTier,
                                      onSelected: (v) async {
                                        setState(() { _srTier = v; _preset = 'custom'; });
                                        await widget.settings.setAnimeSrTier(v);
                                        await _applyVideoEnhancements();
                                        await _savePlaybackPrefs();
                                      },
                                    ),
                                    if (_srTier > 0)
                                      const Padding(
                                        padding: EdgeInsets.only(top: 10),
                                        child: Text('亮度细节锐化，抑制白边与平坦区域噪声。',
                                          style: TextStyle(color: Colors.white60, fontSize: 12)),
                                      ),
                                    const Padding(
                                      padding: EdgeInsets.symmetric(vertical: 14),
                                      child: Divider(height: 1, color: Colors.white12),
                                    ),
                                    const Text('HDR 原生输出', style: TextStyle(
                                      color: Colors.white, fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 6),
                                    const Text('HDR 片源可使用 Android 原生播放器。需要支持 HDR 的屏幕和解码器。SDR 片源保持 SDR。',
                                      style: TextStyle(color: Colors.white60, fontSize: 12, height: 1.4)),
                                    if (Platform.isAndroid)
                                      TextButton.icon(
                                        onPressed: _openNativeHdr,
                                        icon: const Icon(Icons.hdr_on_rounded),
                                        label: const Text('使用原生 HDR 播放'),
                                      ),
                                    const SizedBox(height: 16),
                                    Row(
                                      children: [
                                        Container(
                                          width: 7,
                                          height: 7,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: _srTier > 0
                                                ? const Color(0xFF4ADE80)
                                                : Colors.white30,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          _srTier > 0 ? '已启用锐化' : '未启用锐化',
                                          style: const TextStyle(color: Colors.white60, fontSize: 12.5, fontWeight: FontWeight.w600),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (sideVisible) Positioned(right: 0, top: 0, bottom: 0, width: 280, child: _landscapePanel()),
          ],
        ),
      ),
    );
  }
}

class _SubSliderRow extends StatelessWidget {
  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  const _SubSliderRow({
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        children: [
          Row(
            children: [
              Text(label, style: const TextStyle(color: Colors.white, fontSize: 13.5)),
              const Spacer(),
              Text(valueText, style: const TextStyle(color: Color(0xFFA394FF), fontSize: 12.5, fontWeight: FontWeight.w700)),
            ],
          ),
          Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _GlassSheetContainer extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;

  const _GlassSheetContainer({
    required this.title,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: LiquidGlassBox(
          borderRadius: BorderRadius.circular(24),
          blur: 26,
          tint: const Color(0xBF121524),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (trailing != null) trailing!,
                  ],
                ),
                const SizedBox(height: 10),
                Flexible(child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EnhanceDropdownRow extends StatelessWidget {
  final String label;
  final String valueLabel;
  final List<(int, String)> options;
  final int selectedValue;
  final ValueChanged<int> onSelected;

  const _EnhanceDropdownRow({
    required this.label,
    required this.valueLabel,
    required this.options,
    required this.selectedValue,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w700),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: PopupMenuButton<int>(
              color: const Color(0xF01C1F2A),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              elevation: 16,
              offset: const Offset(0, 36),
              onSelected: onSelected,
              itemBuilder: (_) => [
                for (final (val, title) in options)
                  PopupMenuItem<int>(
                    value: val,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: val == selectedValue ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ),
                        if (val == selectedValue) ...[
                          const SizedBox(width: 12),
                          const Icon(Icons.check_rounded, color: Colors.white, size: 18),
                        ],
                      ],
                    ),
                  ),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: Colors.white.withValues(alpha: 0.06),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        valueLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.unfold_more_rounded, color: Colors.white54, size: 17),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
