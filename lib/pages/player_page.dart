import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/dandanplay_service.dart';
import '../state/app_settings.dart';
import '../theme/ir_theme.dart';
import '../widgets/danmaku_overlay.dart';
import '../widgets/media_logo_title.dart';

class PlayerPage extends StatefulWidget {
  final String itemId;
  final String title;
  final String streamUrl;
  final String? seriesName;
  final int? episodeNumber;
  final bool preferMovie;
  final AppSettings settings;

  const PlayerPage({
    super.key,
    required this.itemId,
    required this.title,
    required this.streamUrl,
    required this.settings,
    this.seriesName,
    this.episodeNumber,
    this.preferMovie = false,
  });

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  late final Player _player;
  late final VideoController _controller;

  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Tracks>? _tracksSub;
  StreamSubscription<Track>? _trackSub;

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _playing = false;
  bool _buffering = true;
  bool _showControls = true;
  bool _landscape = false;
  double _rate = 1.0;
  String? _error;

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

  // Super-resolution tier (0=基础, 1=性能, 2=质量)
  late int _srTier;

  String get _resumeKey => 'ir_emby_pos_${widget.itemId}';

  @override
  void initState() {
    super.initState();
    _danmakuEnabled = widget.settings.danmakuEnabled;
    _srTier = widget.settings.animeSrTier;
    _player = Player();
    _controller = VideoController(_player);
    _initPlayback();
    _loadDanmakuAuto();
  }

  Future<void> _applySuperResolution(int tier) async {
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    try {
      if (tier == 0) {
        // 基础：省电低负载
        await platform.setProperty('scale', 'bilinear');
        await platform.setProperty('dscale', 'bilinear');
        await platform.setProperty('cscale', 'bilinear');
        await platform.setProperty('sharpen', '0');
        await platform.setProperty('deband', 'no');
      } else if (tier == 1) {
        // 性能：均衡清晰锐利
        await platform.setProperty('scale', 'spline36');
        await platform.setProperty('dscale', 'mitchell');
        await platform.setProperty('cscale', 'spline36');
        await platform.setProperty('sharpen', '0.45');
        await platform.setProperty('deband', 'no');
      } else {
        // 质量：抗振铃缩放 + 去色带 + 强锐化
        await platform.setProperty('scale', 'ewa_lanczossharp');
        await platform.setProperty('dscale', 'ewa_lanczos');
        await platform.setProperty('cscale', 'ewa_lanczossharp');
        await platform.setProperty('scale-antiring', '0.7');
        await platform.setProperty('sharpen', '0.80');
        await platform.setProperty('deband', 'yes');
      }
    } catch (_) {
      // 某些后端不支持全部属性时静默忽略
    }
  }

  void _showSuperResSheet() {
    const items = [
      (0, '基础', '原生双线性缩放，省电低发热'),
      (1, '性能（推荐）', 'spline36 缩放 + 轻度锐化，清晰均衡'),
      (2, '质量', 'ewa_lanczossharp + 抗振铃 + 去色带 + 强锐化'),
    ];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _GlassSheetContainer(
        title: '动漫超分画质',
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: items.length,
          separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.white12),
          itemBuilder: (_, i) {
            final (tier, name, desc) = items[i];
            final selected = _srTier == tier;
            return ListTile(
              title: Text(
                name,
                style: TextStyle(
                  color: selected ? const Color(0xFFA394FF) : Colors.white,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              subtitle: Text(desc, style: const TextStyle(color: Colors.white60, fontSize: 12)),
              trailing: selected ? const Icon(Icons.check_rounded, color: Color(0xFFA394FF)) : null,
              onTap: () async {
                setState(() => _srTier = tier);
                await widget.settings.setAnimeSrTier(tier);
                await _applySuperResolution(tier);
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
            );
          },
        ),
      ),
    );
  }

  Future<void> _initPlayback() async {
    _player.stream.playing.listen((v) {
      if (mounted) setState(() => _playing = v);
    });
    _player.stream.buffering.listen((v) {
      if (mounted) setState(() => _buffering = v);
    });
    _player.stream.duration.listen((d) {
      if (mounted) setState(() => _duration = d);
    });
    _player.stream.error.listen((err) {
      if (mounted && err.isNotEmpty) setState(() => _error = err);
    });
    _posSub = _player.stream.position.listen((pos) {
      if (mounted) setState(() => _position = pos);
    });
    _tracksSub = _player.stream.tracks.listen((tracks) {
      if (!mounted) return;
      setState(() {
        _audioTracks = tracks.audio;
        _subtitleTracks = tracks.subtitle;
      });
    });
    _trackSub = _player.stream.track.listen((track) {
      if (!mounted) return;
      setState(() {
        _activeAudio = track.audio;
        _activeSubtitle = track.subtitle;
      });
    });

    try {
      await _applySuperResolution(_srTier);
      await _player.open(Media(widget.streamUrl), play: true);
      final prefs = await SharedPreferences.getInstance();
      final savedSec = prefs.getInt(_resumeKey) ?? 0;
      if (savedSec > 5) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        await _player.seek(Duration(seconds: savedSec));
      }
    } catch (e) {
      if (mounted) setState(() => _error = '播放初始化失败：$e');
    }
  }

  Future<void> _loadDanmakuAuto() async {
    final query = (widget.seriesName?.trim().isNotEmpty ?? false)
        ? widget.seriesName!.trim()
        : widget.title.trim();
    if (query.isEmpty) return;

    setState(() {
      _danmakuLoading = true;
      _danmakuHint = null;
    });

    try {
      final hits = await DandanplayService.searchEpisodes(
        anime: query,
        episodeNumber: widget.episodeNumber,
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

  Future<void> _saveProgress() async {
    if (_position.inSeconds < 5) return;
    final prefs = await SharedPreferences.getInstance();
    if (_duration.inSeconds > 0 && _position.inSeconds >= _duration.inSeconds - 15) {
      await prefs.remove(_resumeKey);
    } else {
      await prefs.setInt(_resumeKey, _position.inSeconds);
    }
  }

  Future<void> _toggleLandscape() async {
    _landscape = !_landscape;
    if (_landscape) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    if (mounted) setState(() {});
  }

  Future<void> _cycleSpeed() async {
    const speeds = [0.75, 1.0, 1.25, 1.5, 2.0];
    final idx = speeds.indexOf(_rate);
    final next = speeds[(idx + 1) % speeds.length];
    await _player.setRate(next);
    if (mounted) setState(() => _rate = next);
  }

  String _trackLabel({required String id, String? title, String? language}) {
    if (id == 'no') return '关闭';
    if (id == 'auto') return '自动';
    final parts = <String>[];
    if (title != null && title.trim().isNotEmpty) parts.add(title.trim());
    if (language != null && language.trim().isNotEmpty) parts.add(language.trim().toUpperCase());
    return parts.isNotEmpty ? parts.join(' · ') : '轨道 $id';
  }

  void _showAudioSheet() {
    final tracks = _audioTracks.isNotEmpty ? _audioTracks : [AudioTrack.auto()];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _GlassSheetContainer(
        title: '音轨切换',
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: tracks.length,
          separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.white12),
          itemBuilder: (_, i) {
            final t = tracks[i];
            final selected = _activeAudio?.id == t.id;
            return ListTile(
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
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _GlassSheetContainer(
        title: '字幕轨道',
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: tracks.length,
          separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.white12),
          itemBuilder: (_, i) {
            final t = tracks[i];
            final selected = _activeSubtitle?.id == t.id;
            return ListTile(
              title: Text(
                _trackLabel(id: t.id, title: t.title, language: t.language),
                style: TextStyle(
                  color: selected ? const Color(0xFFA394FF) : Colors.white,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
              trailing: selected ? const Icon(Icons.check_rounded, color: Color(0xFFA394FF)) : null,
              onTap: () async {
                await _player.setSubtitleTrack(t);
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
            );
          },
        ),
      ),
    );
  }

  void _showDanmakuSheet() {
    final searchCtrl = TextEditingController(
      text: (widget.seriesName?.trim().isNotEmpty ?? false) ? widget.seriesName!.trim() : widget.title,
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
                                  episodeNumber: widget.episodeNumber,
                                  appId: widget.settings.dandanAppId,
                                  appSecret: widget.settings.dandanAppSecret,
                                );
                                setSheet(() => hits = res);
                                if (res.isEmpty) {
                                  setSheet(() => err = '未搜索到匹配剧集');
                                }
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
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: hits.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.white12),
                      itemBuilder: (_, i) {
                        final h = hits[i];
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            h.animeTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 13.5),
                          ),
                          subtitle: Text(
                            h.episodeTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white60, fontSize: 12),
                          ),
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
    _saveProgress();
    _posSub?.cancel();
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
    final logoTitle = (widget.seriesName?.trim().isNotEmpty ?? false) ? widget.seriesName!.trim() : widget.title;

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: () => setState(() => _showControls = !_showControls),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: Video(
                controller: _controller,
                controls: NoVideoControls,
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
            if (_buffering && _error == null)
              const Center(
                child: CircularProgressIndicator(color: Color(0xFFA394FF)),
              ),
            if (_error != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                ),
              ),
            if (_showControls)
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xC2000000),
                      Colors.transparent,
                      Colors.transparent,
                      Color(0xD6000000),
                    ],
                  ),
                ),
                child: SafeArea(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
                        child: Row(
                          children: [
                            IconButton(
                              icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                            Expanded(
                              child: ListenableBuilder(
                                listenable: widget.settings,
                                builder: (_, __) => Row(
                                  children: [
                                    Flexible(
                                      child: MediaLogoTitle(
                                        tmdbApiKey: widget.settings.tmdbApiKey,
                                        title: logoTitle,
                                        preferMovie: widget.preferMovie,
                                        maxHeight: 34,
                                        maxWidth: 168,
                                        maxLines: 1,
                                        fallbackStyle: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    if (widget.episodeNumber != null && widget.episodeNumber! > 0) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.16),
                                          borderRadius: BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          'E${widget.episodeNumber!.toString().padLeft(2, '0')}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            // 弹幕按钮
                            IconButton(
                              tooltip: '弹幕',
                              icon: _danmakuLoading
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFA394FF)),
                                    )
                                  : Icon(
                                      _danmakuEnabled ? Icons.subtitles_rounded : Icons.comments_disabled_rounded,
                                      color: _danmakuEnabled ? const Color(0xFFA394FF) : Colors.white54,
                                      size: 21,
                                    ),
                              onPressed: _showDanmakuSheet,
                            ),
                            // 音轨切换
                            IconButton(
                              tooltip: '音轨',
                              icon: const Icon(Icons.audiotrack_rounded, color: Colors.white, size: 21),
                              onPressed: _showAudioSheet,
                            ),
                            // 字幕切换
                            IconButton(
                              tooltip: '字幕',
                              icon: const Icon(Icons.closed_caption_rounded, color: Colors.white, size: 21),
                              onPressed: _showSubtitleSheet,
                            ),
                            // 超分画质档位（基础 / 性能 / 质量）
                            TextButton(
                              onPressed: _showSuperResSheet,
                              style: TextButton.styleFrom(
                                minimumSize: Size.zero,
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                              ),
                              child: Text(
                                _srTier == 0 ? '基础' : (_srTier == 2 ? '质量' : '性能'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: _cycleSpeed,
                              style: TextButton.styleFrom(
                                minimumSize: Size.zero,
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              ),
                              child: Text(
                                '${_rate}x',
                                style: const TextStyle(
                                  color: Color(0xFFA394FF),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            iconSize: 34,
                            color: Colors.white,
                            icon: const Icon(Icons.replay_10_rounded),
                            onPressed: () {
                              final target = _position - const Duration(seconds: 10);
                              _player.seek(target < Duration.zero ? Duration.zero : target);
                            },
                          ),
                          const SizedBox(width: 24),
                          IconButton(
                            iconSize: 56,
                            color: Colors.white,
                            icon: Icon(
                              _playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_filled_rounded,
                            ),
                            onPressed: () => _player.playOrPause(),
                          ),
                          const SizedBox(width: 24),
                          IconButton(
                            iconSize: 34,
                            color: Colors.white,
                            icon: const Icon(Icons.forward_10_rounded),
                            onPressed: () {
                              final target = _position + const Duration(seconds: 10);
                              _player.seek(_duration > Duration.zero && target > _duration ? _duration : target);
                            },
                          ),
                        ],
                      ),
                      const Spacer(),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
                        child: Row(
                          children: [
                            Text(
                              _fmt(_position),
                              style: const TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                            Expanded(
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 3,
                                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                                  activeTrackColor: IrPalette.dark.accentLight,
                                  inactiveTrackColor: Colors.white24,
                                  thumbColor: Colors.white,
                                ),
                                child: Slider(
                                  value: curMs,
                                  min: 0,
                                  max: maxMs,
                                  onChanged: (v) => _player.seek(Duration(milliseconds: v.toInt())),
                                ),
                              ),
                            ),
                            Text(
                              _fmt(_duration),
                              style: const TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                            IconButton(
                              icon: Icon(
                                _landscape ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                                color: Colors.white,
                              ),
                              onPressed: _toggleLandscape,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _GlassSheetContainer extends StatelessWidget {
  final String title;
  final Widget child;

  const _GlassSheetContainer({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              decoration: BoxDecoration(
                color: const Color(0xCC12121E),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Flexible(child: child),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
