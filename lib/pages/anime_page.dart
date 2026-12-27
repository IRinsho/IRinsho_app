import 'package:flutter/material.dart';

import '../data/bangumi_service.dart';
import '../data/emby_service.dart';
import '../state/app_settings.dart';
import '../theme/ir_theme.dart';
import '../widgets/bounce_tap.dart';
import '../widgets/media_logo_title.dart';
import 'player_page.dart';

class AnimePage extends StatefulWidget {
  final AppSettings settings;

  const AnimePage({super.key, required this.settings});

  @override
  State<AnimePage> createState() => _AnimePageState();
}

class _AnimePageState extends State<AnimePage> {
  int _section = 0; // 0 = Bangumi 放送表, 1 = Emby 影院
  int _weekday = DateTime.now().weekday; // 1..7

  // Bangumi state
  List<BangumiDay> _days = const [];
  Map<int, int> _watched = {};
  bool _bgmLoading = true;
  String? _bgmError;

  // Emby state
  List<EmbyMediaItem> _embyItems = const [];
  bool _embyLoading = false;
  String? _embyError;

  @override
  void initState() {
    super.initState();
    _loadBangumi();
    if (widget.settings.hasEmbyConfig) {
      _loadEmby();
    }
  }

  Future<void> _loadBangumi() async {
    setState(() {
      _bgmLoading = true;
      _bgmError = null;
    });
    try {
      final results = await Future.wait([
        BangumiService.fetchCalendar(),
        BangumiService.loadWatchedMap(),
      ]);
      if (!mounted) return;
      setState(() {
        _days = results[0] as List<BangumiDay>;
        _watched = results[1] as Map<int, int>;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _bgmError = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _bgmLoading = false);
    }
  }

  Future<void> _loadEmby() async {
    if (!widget.settings.hasEmbyConfig) return;
    setState(() {
      _embyLoading = true;
      _embyError = null;
    });
    try {
      final items = await EmbyService.fetchLibrary(
        serverUrl: widget.settings.embyServerUrl,
        apiKey: widget.settings.embyApiKey,
        userId: widget.settings.embyUserId,
      );
      if (!mounted) return;
      setState(() => _embyItems = items);
    } catch (e) {
      if (!mounted) return;
      setState(() => _embyError = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _embyLoading = false);
    }
  }

  Future<void> _updateWatched(BangumiAnime anime, int ep) async {
    await BangumiService.setWatchedEpisode(anime.id, ep);
    if (!mounted) return;
    setState(() {
      if (ep <= 0) {
        _watched.remove(anime.id);
      } else {
        _watched[anime.id] = ep;
      }
    });
  }

  void _openAnimeSheet(BangumiAnime anime, IrPalette p) {
    final ep = _watched[anime.id] ?? 0;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.bg2,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final current = _watched[anime.id] ?? ep;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: p.line,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          width: 82,
                          height: 114,
                          child: anime.imageUrl.isNotEmpty
                              ? Image.network(anime.imageUrl, fit: BoxFit.cover)
                              : Container(color: p.panel),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            MediaLogoTitle(
                              tmdbApiKey: widget.settings.tmdbApiKey,
                              title: anime.displayName,
                              altTitle: anime.name,
                              maxHeight: 46,
                              maxWidth: 210,
                              fallbackStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.ink),
                            ),
                            if (anime.name.isNotEmpty && anime.name != anime.displayName) ...[
                              const SizedBox(height: 4),
                              Text(anime.name, style: TextStyle(fontSize: 12, color: p.ink3)),
                            ],
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: [
                                if (anime.score > 0)
                                  Text(
                                    '★ ${anime.score.toStringAsFixed(1)}',
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.accentLight),
                                  ),
                                if (anime.airDate.isNotEmpty)
                                  Text(anime.airDate, style: TextStyle(fontSize: 12.5, color: p.ink2)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (anime.summary.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      anime.summary,
                      maxLines: 5,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13.5, height: 1.55, color: p.ink2),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: p.panel,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: p.line),
                    ),
                    child: Row(
                      children: [
                        Text('追番进度', style: TextStyle(color: p.ink, fontSize: 14, fontWeight: FontWeight.w600)),
                        const Spacer(),
                        IconButton(
                          icon: Icon(Icons.remove_circle_outline_rounded, color: p.ink2),
                          onPressed: current <= 0
                              ? null
                              : () async {
                                  await _updateWatched(anime, current - 1);
                                  setSheetState(() {});
                                },
                        ),
                        Text(
                          current == 0 ? '未看' : '看到第 $current 集',
                          style: TextStyle(color: p.accentLight, fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                        IconButton(
                          icon: Icon(Icons.add_circle_rounded, color: p.accentLight),
                          onPressed: () async {
                            await _updateWatched(anime, current + 1);
                            setSheetState(() {});
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: p.accent,
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: const Icon(Icons.play_circle_outline_rounded, size: 20),
                      label: const Text('去 Emby 在线观看'),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        setState(() => _section = 1);
                        if (!widget.settings.hasEmbyConfig) {
                          _showEmbyConnectDialog(p);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showEmbyConnectDialog(IrPalette p) {
    final urlCtrl = TextEditingController(text: widget.settings.embyServerUrl);
    final userCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final keyCtrl = TextEditingController(text: widget.settings.embyApiKey);
    bool useApiKey = widget.settings.embyApiKey.isNotEmpty;
    bool busy = false;
    String? err;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: p.bg2,
          title: Text('连接 Emby 服务器', style: TextStyle(color: p.ink, fontSize: 18, fontWeight: FontWeight.w700)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: urlCtrl,
                  style: TextStyle(color: p.ink, fontSize: 13.5),
                  decoration: const InputDecoration(
                    labelText: '服务器地址',
                    hintText: 'https://your-emby:8096',
                  ),
                ),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: false, label: Text('账号登录')),
                    ButtonSegment(value: true, label: Text('API Key')),
                  ],
                  selected: {useApiKey},
                  onSelectionChanged: (v) => setDlg(() => useApiKey = v.first),
                ),
                const SizedBox(height: 12),
                if (!useApiKey) ...[
                  TextField(
                    controller: userCtrl,
                    style: TextStyle(color: p.ink, fontSize: 13.5),
                    decoration: const InputDecoration(labelText: '用户名'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: passCtrl,
                    obscureText: true,
                    style: TextStyle(color: p.ink, fontSize: 13.5),
                    decoration: const InputDecoration(labelText: '密码'),
                  ),
                ] else
                  TextField(
                    controller: keyCtrl,
                    style: TextStyle(color: p.ink, fontSize: 13.5),
                    decoration: const InputDecoration(labelText: 'Emby API Key'),
                  ),
                if (err != null) ...[
                  const SizedBox(height: 10),
                  Text(err!, style: const TextStyle(color: Color(0xFFEF4444), fontSize: 12.5)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.of(ctx).pop(),
              child: Text('取消', style: TextStyle(color: p.ink2)),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: p.accent, foregroundColor: Colors.white),
              onPressed: busy
                  ? null
                  : () async {
                      setDlg(() {
                        busy = true;
                        err = null;
                      });
                      try {
                        if (useApiKey) {
                          if (urlCtrl.text.trim().isEmpty || keyCtrl.text.trim().isEmpty) {
                            throw Exception('请填写服务器地址与 API Key');
                          }
                          await widget.settings.saveEmbyConfig(
                            serverUrl: EmbyService.normalizeServer(urlCtrl.text),
                            apiKey: keyCtrl.text.trim(),
                            userId: '',
                          );
                        } else {
                          final auth = await EmbyService.authenticate(
                            serverUrl: urlCtrl.text,
                            username: userCtrl.text,
                            password: passCtrl.text,
                          );
                          await widget.settings.saveEmbyConfig(
                            serverUrl: auth.serverUrl,
                            apiKey: auth.accessToken,
                            userId: auth.userId,
                          );
                        }
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        _loadEmby();
                      } catch (e) {
                        setDlg(() {
                          err = e.toString().replaceFirst('Exception: ', '');
                          busy = false;
                        });
                      }
                    },
              child: Text(busy ? '连接中…' : '连接'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openEmbyItem(EmbyMediaItem item, IrPalette p) async {
    if (!item.isSeries) {
      final url = EmbyService.streamUrl(
        serverUrl: widget.settings.embyServerUrl,
        apiKey: widget.settings.embyApiKey,
        itemId: item.id,
      );
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PlayerPage(
            itemId: item.id,
            title: item.name,
            seriesName: item.name,
            preferMovie: true,
            streamUrl: url,
            settings: widget.settings,
          ),
        ),
      );
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.bg2,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.58,
        maxChildSize: 0.88,
        builder: (ctx, scrollCtrl) => FutureBuilder<List<EmbyMediaItem>>(
          future: EmbyService.fetchEpisodes(
            serverUrl: widget.settings.embyServerUrl,
            apiKey: widget.settings.embyApiKey,
            userId: widget.settings.embyUserId,
            seriesId: item.id,
          ),
          builder: (ctx, snap) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
                  child: MediaLogoTitle(
                    tmdbApiKey: widget.settings.tmdbApiKey,
                    title: item.name,
                    maxHeight: 42,
                    maxWidth: 230,
                    maxLines: 1,
                    fallbackStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.ink),
                  ),
                ),
                Divider(height: 1, color: p.line),
                Expanded(
                  child: snap.connectionState == ConnectionState.waiting
                      ? Center(child: CircularProgressIndicator(color: p.accentLight))
                      : snap.hasError
                          ? Center(
                              child: Text(
                                '${snap.error}'.replaceFirst('Exception: ', ''),
                                style: TextStyle(color: p.ink3),
                              ),
                            )
                          : ListView.separated(
                              controller: scrollCtrl,
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                              itemCount: snap.data?.length ?? 0,
                              separatorBuilder: (_, __) => const SizedBox(height: 8),
                              itemBuilder: (_, i) {
                                final ep = snap.data![i];
                                final label = ep.indexNumber > 0
                                    ? 'S${ep.parentIndexNumber}E${ep.indexNumber.toString().padLeft(2, '0')}  ${ep.name}'
                                    : ep.name;
                                return ListTile(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    side: BorderSide(color: p.line),
                                  ),
                                  tileColor: p.panel,
                                  leading: Icon(Icons.play_circle_filled_rounded, color: p.accentLight),
                                  title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.ink, fontSize: 14.5)),
                                  onTap: () {
                                    Navigator.of(ctx).pop();
                                    final url = EmbyService.streamUrl(
                                      serverUrl: widget.settings.embyServerUrl,
                                      apiKey: widget.settings.embyApiKey,
                                      itemId: ep.id,
                                    );
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => PlayerPage(
                                          itemId: ep.id,
                                          title: '${item.name} · $label',
                                          seriesName: item.name,
                                          episodeNumber: ep.indexNumber > 0 ? ep.indexNumber : null,
                                          streamUrl: url,
                                          settings: widget.settings,
                                        ),
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'ANIME / 03',
                      style: TextStyle(fontSize: 11, letterSpacing: 2, color: p.accentLight, fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    if (_section == 1 && widget.settings.hasEmbyConfig)
                      IconButton(
                        tooltip: '切换/断开 Emby',
                        icon: Icon(Icons.settings_ethernet_rounded, size: 20, color: p.ink2),
                        onPressed: () => _showEmbyConnectDialog(p),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _section == 0 ? '每日放送表' : 'Emby 影院',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: p.ink),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 0, label: Text('Bangumi 放送')),
                      ButtonSegment(value: 1, label: Text('Emby 在线')),
                    ],
                    selected: {_section},
                    onSelectionChanged: (set) {
                      setState(() => _section = set.first);
                      if (_section == 1 && widget.settings.hasEmbyConfig && _embyItems.isEmpty) {
                        _loadEmby();
                      }
                    },
                    style: ButtonStyle(
                      backgroundColor: WidgetStateProperty.resolveWith(
                        (st) => st.contains(WidgetState.selected)
                            ? p.accent.withValues(alpha: p.isDark ? 0.34 : 0.16)
                            : p.panel,
                      ),
                      foregroundColor: WidgetStateProperty.resolveWith(
                        (st) => st.contains(WidgetState.selected) ? p.ink : p.ink2,
                      ),
                      side: WidgetStatePropertyAll(BorderSide(color: p.line)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _section == 0 ? _buildBangumiView(p) : _buildEmbyView(p),
          ),
        ],
      ),
    );
  }

  Widget _buildBangumiView(IrPalette p) {
    if (_bgmLoading) {
      return Center(child: CircularProgressIndicator(color: p.accentLight));
    }
    if (_bgmError != null && _days.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_bgmError!, style: TextStyle(color: p.ink3)),
            const SizedBox(height: 12),
            TextButton(onPressed: _loadBangumi, child: const Text('重试')),
          ],
        ),
      );
    }

    final currentDay = _days.firstWhere(
      (d) => d.weekdayId == _weekday,
      orElse: () => _days.isNotEmpty ? _days.first : const BangumiDay(weekdayId: 1, label: '星期一', items: []),
    );

    return Column(
      children: [
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: _days.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final d = _days[i];
              final active = d.weekdayId == _weekday;
              return ChoiceChip(
                label: Text(d.label.replaceFirst('星期', '周')),
                selected: active,
                onSelected: (_) => setState(() => _weekday = d.weekdayId),
                selectedColor: p.accent.withValues(alpha: p.isDark ? 0.34 : 0.16),
                backgroundColor: p.panel,
                labelStyle: TextStyle(
                  color: active ? p.ink : p.ink2,
                  fontSize: 12.5,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                ),
                side: BorderSide(color: active ? p.accentLight : p.line),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 114),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.68,
            ),
            itemCount: currentDay.items.length,
            itemBuilder: (_, i) {
              final anime = currentDay.items[i];
              final ep = _watched[anime.id] ?? 0;
              return BounceTap(
                enabled: widget.settings.springMotion,
                onTap: () => _openAnimeSheet(anime, p),
                child: Container(
                  decoration: BoxDecoration(
                    color: p.panel,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: p.line),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (anime.imageUrl.isNotEmpty)
                        Image.network(
                          anime.imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(color: p.panelElevated),
                        )
                      else
                        Container(color: p.panelElevated),
                      // 底部暗渐变衬托 TMDB Logo 标志
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: const [0.45, 1.0],
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.88),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (anime.score > 0)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.68),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              anime.score.toStringAsFixed(1),
                              style: const TextStyle(color: Color(0xFFFDE047), fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      if (ep > 0)
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: p.accent,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '第 $ep 集',
                              style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      Positioned(
                        left: 10,
                        right: 10,
                        bottom: 10,
                        child: MediaLogoTitle(
                          tmdbApiKey: widget.settings.tmdbApiKey,
                          title: anime.displayName,
                          altTitle: anime.name,
                          maxHeight: 40,
                          maxWidth: 140,
                          alignment: Alignment.bottomLeft,
                          fallbackStyle: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            height: 1.25,
                            shadows: [Shadow(color: Colors.black87, blurRadius: 6)],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildEmbyView(IrPalette p) {
    if (!widget.settings.hasEmbyConfig) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: p.panel,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: p.line),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.live_tv_rounded, size: 46, color: p.accentLight),
                const SizedBox(height: 14),
                Text('连接你的 Emby 服务器', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.ink)),
                const SizedBox(height: 8),
                Text(
                  '使用 media_kit 直连在线流式播放，不下载占用手机空间。',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, height: 1.55, color: p.ink2),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: p.accent,
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  ),
                  icon: const Icon(Icons.link_rounded),
                  label: const Text('立即连接'),
                  onPressed: () => _showEmbyConnectDialog(p),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_embyLoading) {
      return Center(child: CircularProgressIndicator(color: p.accentLight));
    }
    if (_embyError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_embyError!, style: TextStyle(color: p.ink3)),
            const SizedBox(height: 12),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(onPressed: _loadEmby, child: const Text('重试')),
                TextButton(onPressed: () => _showEmbyConnectDialog(p), child: const Text('重新配置')),
              ],
            ),
          ],
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 114),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.72,
      ),
      itemCount: _embyItems.length,
      itemBuilder: (_, i) {
        final item = _embyItems[i];
        final poster = item.hasPrimaryImage
            ? EmbyService.imageUrl(widget.settings.embyServerUrl, item.id)
            : '';
        return BounceTap(
          enabled: widget.settings.springMotion,
          onTap: () => _openEmbyItem(item, p),
          child: Container(
            decoration: BoxDecoration(
              color: p.panel,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: p.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (poster.isNotEmpty)
                  Image.network(
                    poster,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      color: p.panelElevated,
                      child: Icon(Icons.movie_outlined, color: p.ink3),
                    ),
                  )
                else
                  Container(
                    color: p.panelElevated,
                    child: Center(child: Icon(Icons.movie_outlined, color: p.ink3, size: 32)),
                  ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.45, 1.0],
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.88),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 10,
                  child: MediaLogoTitle(
                    tmdbApiKey: widget.settings.tmdbApiKey,
                    title: item.name,
                    preferMovie: !item.isSeries,
                    maxHeight: 40,
                    maxWidth: 140,
                    alignment: Alignment.bottomLeft,
                    maxLines: 2,
                    fallbackStyle: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      height: 1.25,
                      shadows: [Shadow(color: Colors.black87, blurRadius: 6)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
