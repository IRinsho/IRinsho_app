import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/bangumi_service.dart';
import '../data/archive_models.dart';
import 'global_search_page.dart';
import '../data/home_layout.dart';
import 'home_layout_page.dart';
import 'watch_calendar_page.dart';
import 'watch_plan_page.dart';
import '../data/custom_source_service.dart';
import '../data/emby_service.dart';
import '../data/episode_seasons.dart';
import '../data/kazumi_rule_service.dart';
import '../data/tmdb_service.dart';
import '../state/app_settings.dart';
import '../theme/ir_theme.dart';
import '../widgets/bounce_tap.dart';
import '../widgets/artwork_accent.dart';
import '../widgets/emby_collection_shelf.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/media_logo_title.dart';
import '../widgets/media_motion.dart';
import 'anime_detail_page.dart';
import 'player_page.dart';

class AnimePage extends StatefulWidget {
  final AppSettings settings;
  final bool embedded;
  final bool active;
  final bool serverOnly;
  final ArchiveData? archive;

  const AnimePage({super.key, required this.settings, this.embedded = false, this.active = true, this.serverOnly = false, this.archive});

  @override
  State<AnimePage> createState() => _AnimePageState();
}

class _AnimePageState extends State<AnimePage> {
  int _tab = 0; // 0=首页, 1=收藏, 2=服务器, 3=我的

  // Hero carousel state
  final PageController _heroController = PageController();
  int _heroIndex = 0;
  Timer? _heroTimer;

  // User-imported Kazumi rules
  List<KazumiRule> _kazumiRules = const [];

  // Bangumi state
  List<BangumiDay> _days = const [];
  Map<int, int> _watched = {};
  final Map<int, String> _weekdayCoverCache = {};
  bool _bgmLoading = true;
  String? _bgmError;

  // Emby state & caches (prevents re-fetching & reduces jank on tab switch)
  List<EmbyMediaItem> _embyItems = const [];
  List<EmbyMediaItem> _resumeItems = const [];
  List<EmbyMediaItem> _favorites = const [];
  List<EmbyView> _views = const [];
  final Map<String, List<EmbyMediaItem>> _viewItemsCache = {};
  List<EmbyMediaItem> _carouselViewItems = const [];
  int _pingMs = -1;
  bool _embyLoading = false;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  Color get _pageBg => _isDark ? const Color(0xFF0A0C14) : const Color(0xFFF4F6FB);
  Color get _fgColor => _isDark ? Colors.white : const Color(0xFF111827);
  Color get _subFgColor => _isDark ? Colors.white60 : const Color(0xFF4B5563);
  Color get _cardTint => _isDark ? const Color(0x80151A2C) : const Color(0xCCFFFFFF);

  @override
  void initState() {
    super.initState();
    if (widget.serverOnly) {
      final s = widget.settings;
      if (s.hasEmbyConfig) {
        EmbyService.pingServer(s.embyServerUrl, s.embyApiKey).then<void>((ms) {
          if (mounted) setState(() => _pingMs = ms);
        }).catchError((Object _) {});
      }
      return;
    }
    _loadBangumi();
    _loadKazumiRules();
    if (widget.settings.hasEmbyConfig) {
      _loadEmbyAll();
      if (widget.settings.carouselSource == 4 && widget.settings.carouselViewId.isNotEmpty) {
        _loadCarouselCollection(widget.settings.carouselViewId);
      }
    }
    _startHeroTimer();
  }

  @override
  void dispose() {
    _heroTimer?.cancel();
    _heroController.dispose();
    super.dispose();
  }

  void _startHeroTimer() {
    _heroTimer?.cancel();
    final intervalSec = widget.settings.carouselIntervalSec.clamp(3, 15);
    _heroTimer = Timer.periodic(Duration(seconds: intervalSec), (_) {
      if (!mounted || !widget.active || _tab != 0 || !_heroController.hasClients ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused ||
          ModalRoute.of(context)?.isCurrent == false || MediaQuery.disableAnimationsOf(context)) return;
      final slides = _buildHeroSlides();
      if (slides.length <= 1) return;
      final next = (_heroIndex + 1) % slides.length;
      try {
        _heroController.animateToPage(
          next,
          duration: const Duration(milliseconds: 520),
          curve: Curves.easeOutCubic,
        );
      } catch (_) {}
    });
  }

  Future<void> _loadKazumiRules() async {
    try {
      final rules = await KazumiRuleService.loadRules();
      if (!mounted) return;
      setState(() => _kazumiRules = rules);
    } catch (_) {}
  }

  Future<void> _loadCarouselCollection(String viewId) async {
    final s = widget.settings;
    if (!s.hasEmbyConfig || viewId.isEmpty) return;
    if (_viewItemsCache.containsKey(viewId)) {
      if (mounted) setState(() => _carouselViewItems = _viewItemsCache[viewId]!);
      return;
    }
    try {
      final items = await EmbyService.fetchLibrary(
        serverUrl: s.embyServerUrl,
        apiKey: s.embyApiKey,
        userId: s.embyUserId,
        animeOnly: false,
        parentId: viewId,
      );
      if (!mounted) return;
      setState(() {
        _viewItemsCache[viewId] = items;
        _carouselViewItems = items;
        _heroIndex = 0;
      });
      if (_heroController.hasClients) {
        _heroController.jumpToPage(0);
      }
    } catch (_) {}
  }

  List<_HeroSlide> _buildHeroSlides() {
    final s = widget.settings;
    final limit = s.carouselCount.clamp(3, 10);
    final slides = <_HeroSlide>[];

    void addEmbyList(List<EmbyMediaItem> list) {
      for (final item in list) {
        if (slides.length >= limit) break;
        final img = item.hasBackdrop
            ? EmbyService.backdropImageUrl(s.embyServerUrl, item.id)
            : EmbyService.imageUrl(s.embyServerUrl, item.id);
        slides.add(_HeroSlide(
          title: item.displayTitle,
          overview: item.overview,
          imageUrl: img,
          fallbackLogoUrl: EmbyService.resolveLogoUrl(s.embyServerUrl, item),
          genres: item.genres.take(3).toList(),
          preferMovie: !item.isSeries,
          embyItem: item,
        ));
      }
    }

    void addBangumiList() {
      for (final day in _days) {
        for (final a in day.items) {
          if (slides.length >= limit) break;
          if (a.imageUrl.isEmpty) continue;
          slides.add(_HeroSlide(
            title: a.displayName,
            altTitle: a.name,
            overview: a.summary,
            imageUrl: a.imageUrl,
            genres: [day.label, if (a.score > 0) '${a.score.toStringAsFixed(1)}分'],
            bangumiItem: a,
          ));
        }
        if (slides.length >= limit) break;
      }
    }

    switch (s.carouselSource) {
      case 1: // 仅 Emby 片库
        addEmbyList(_embyItems);
        break;
      case 2: // 仅 Bangumi 新番
        addBangumiList();
        break;
      case 3: // 仅 Emby 收藏
        addEmbyList(_favorites);
        break;
      case 4: // 指定 Emby 媒体库合集（如追番合集）
        final cached = _viewItemsCache[s.carouselViewId];
        addEmbyList(cached ?? _carouselViewItems);
        if (slides.isEmpty) addEmbyList(_embyItems);
        break;
      default: // 0=混合（Emby 优先，不足用 Bangumi 补齐）
        addEmbyList(_embyItems);
        if (slides.length < limit) addBangumiList();
        break;
    }

    return slides;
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
      final days = results[0] as List<BangumiDay>;
      final rng = math.Random();
      for (final d in days) {
        final withImg = d.items.where((a) => a.imageUrl.isNotEmpty).toList();
        if (withImg.isNotEmpty && !_weekdayCoverCache.containsKey(d.weekdayId)) {
          _weekdayCoverCache[d.weekdayId] = withImg[rng.nextInt(withImg.length)].imageUrl;
        }
      }
      setState(() {
        _days = days;
        _watched = results[1] as Map<int, int>;
        if (days.isEmpty) {
          _bgmError = 'Bangumi 暂未返回新番日历，请稍后重试';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _bgmError = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _bgmLoading = false);
    }
  }

  Future<void> _loadEmbyAll() async {
    final s = widget.settings;
    if (!s.hasEmbyConfig) return;
    setState(() => _embyLoading = true);
    try {
      final results = await Future.wait([
        EmbyService.fetchLibrary(
          serverUrl: s.embyServerUrl,
          apiKey: s.embyApiKey,
          userId: s.embyUserId,
          animeOnly: s.embyAnimeOnly,
        ),
        EmbyService.fetchResumeItems(
          serverUrl: s.embyServerUrl,
          apiKey: s.embyApiKey,
          userId: s.embyUserId,
        ),
        EmbyService.fetchFavorites(
          serverUrl: s.embyServerUrl,
          apiKey: s.embyApiKey,
          userId: s.embyUserId,
        ),
        EmbyService.fetchViews(
          serverUrl: s.embyServerUrl,
          apiKey: s.embyApiKey,
          userId: s.embyUserId,
        ),
        EmbyService.pingServer(s.embyServerUrl, s.embyApiKey),
      ]);
      if (!mounted) return;
      setState(() {
        _embyItems = results[0] as List<EmbyMediaItem>;
        _resumeItems = results[1] as List<EmbyMediaItem>;
        _favorites = results[2] as List<EmbyMediaItem>;
        _views = results[3] as List<EmbyView>;
        _pingMs = results[4] as int;
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _embyLoading = false);
    }
  }

  void _openDetail(EmbyMediaItem item, {Object? heroTag}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AnimeDetailPage(settings: widget.settings, initialItem: item, heroTag: heroTag),
      ),
    ).then((_) {
      if (widget.settings.hasEmbyConfig) _loadEmbyAll();
    });
  }

  void _openWeekdayPage(BangumiDay day) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _BangumiWeekdayPage(
          day: day,
          watched: _watched,
          settings: widget.settings,
          onUpdateWatched: (id, ep) async {
            await BangumiService.setWatchedEpisode(id, ep);
            if (!mounted) return;
            setState(() {
              if (ep <= 0) {
                _watched.remove(id);
              } else {
                _watched[id] = ep;
              }
            });
          },
        ),
      ),
    );
  }

  void _openViewCollection(EmbyView view) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _EmbyCollectionPage(
          view: view,
          settings: widget.settings,
          onSelect: _openDetail,
        ),
      ),
    );
  }

  void _openUnifiedSearch() {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) =>
      GlobalSearchPage(settings: widget.settings, archive: widget.archive)));
  }

  void _showEmbyConnectDialog() {
    final p = IrPalette.dark;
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
          backgroundColor: const Color(0xFF141826),
          title: const Text('连接 Emby 服务器', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: urlCtrl,
                  style: const TextStyle(color: Colors.white, fontSize: 13.5),
                  decoration: const InputDecoration(labelText: '服务器地址', hintText: 'https://your-emby:8096'),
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
                  TextField(controller: userCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: '用户名')),
                  const SizedBox(height: 8),
                  SecretTextField(controller: passCtrl, hasSavedValue: true, labelText: '密码'),
                ] else
                  SecretTextField(
                    controller: keyCtrl,
                    hasSavedValue: widget.settings.embyApiKey.isNotEmpty,
                    labelText: 'API Key',
                  ),
                if (err != null) ...[
                  const SizedBox(height: 10),
                  Text(err!, style: const TextStyle(color: Color(0xFFEF4444), fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: busy ? null : () => Navigator.of(ctx).pop(), child: const Text('取消')),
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
                        _loadEmbyAll();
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

  @override
  Widget build(BuildContext context) {
    if (widget.serverOnly) return Scaffold(backgroundColor: _pageBg, body: _buildServersTab());
    final pages = [
      _buildHomeTab(),
      _buildFavoritesTab(),
      _buildServersTab(),
      _buildProfileSettingsTab(),
    ];

    if (widget.embedded) {
      final p = IrPalette.of(context);
      const labels = ['推荐', '收藏', '服务器', '番剧设置'];
      const icons = [Icons.auto_awesome_rounded, Icons.favorite_outline_rounded, Icons.dns_outlined, Icons.tune_rounded];
      return Scaffold(
        backgroundColor: _pageBg,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Container(
                height: 62,
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 5),
                decoration: BoxDecoration(color: _pageBg, border: Border(bottom: BorderSide(color: p.line))),
                child: Row(
                  children: [
                    Expanded(
                        child: Row(
                          children: [
                            for (var i = 0; i < labels.length; i++)
                              Expanded(child: _AnimeTabButton(label: labels[i], icon: icons[i], selected: _tab == i,
                                onTap: () => setState(() => _tab = i))),
                          ],
                        ),
                    ),
                    IconButton.filledTonal(tooltip: '全局搜索', onPressed: _openUnifiedSearch, icon: const Icon(Icons.search_rounded)),
                  ],
                ),
              ),
              Expanded(child: FadingIndexedStack(index: _tab, motion: widget.settings.springMotion, children: pages)),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: _pageBg,
      extendBody: true,
      // 使用 IndexedStack 保持各 Tab 滚动位置与缓存，切换 0ms 无卡顿、不重复拉取网络数据
      body: IndexedStack(
        index: _tab,
        children: pages,
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(18, 0, 18, 12),
        child: Row(
          children: [
            Expanded(
              child: _AnimeDock(
                currentIndex: _tab,
                onChanged: (i) => setState(() => _tab = i),
              ),
            ),
            const SizedBox(width: 12),
            BounceTap(
              enabled: widget.settings.springMotion,
              onTap: _openUnifiedSearch,
              child: LiquidGlassCircleButton(
                icon: Icons.search_rounded,
                size: 58,
                iconSize: 24,
                blur: 24,
                onTap: _openUnifiedSearch,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /* ================= 图 1：番剧独立首页 ================= */
  Future<void> _playResume(EmbyMediaItem item) async {
    final s = widget.settings;
                      List<EmbyMediaItem> queue = const [];
                      if (item.seriesId.isNotEmpty) {
                        try {
                          final episodes = await EmbyService.fetchEpisodes(
                            serverUrl: s.embyServerUrl,
                            apiKey: s.embyApiKey,
                            userId: s.embyUserId,
                            seriesId: item.seriesId,
                          );
                          queue = groupEpisodesBySeason(episodes).values.expand((e) => e).toList();
                        } catch (_) {}
                      }
                      if (!mounted) return;
                      final url = EmbyService.streamUrl(
                        serverUrl: s.embyServerUrl,
                        apiKey: s.embyApiKey,
                        itemId: item.id,
                      );
                      final backdrop = item.hasBackdrop
                          ? EmbyService.backdropImageUrl(s.embyServerUrl, item.id)
                          : EmbyService.imageUrl(s.embyServerUrl, item.id);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => PlayerPage(
                            itemId: item.id,
                            title: item.episodeCode.isNotEmpty ? '${item.episodeCode} · ${item.name}' : item.name,
                            seriesName: item.displayTitle,
                            genres: item.genres,
                            episodeNumber: item.indexNumber > 0 ? item.indexNumber : null,
                            initialPositionTicks: item.playbackPositionTicks,
                            episodesQueue: queue,
                            mediaSourceId: item.primarySource?.id ?? '',
                            embySubtitleStreams: (item.primarySource?.streams ?? const <EmbyStreamInfo>[])
                                .where((st) => st.type == 'Subtitle').toList(),
                            streamUrl: url,
                            backdropUrl: backdrop,
                            fallbackLogoUrl: EmbyService.resolveLogoUrl(s.embyServerUrl, item),
                            specBadges: item.primarySource?.specBadges ?? const [],
                            settings: s,
                          ),
                        ),
                      ).then((_) {
                        if (widget.settings.hasEmbyConfig) _loadEmbyAll();
                      });
  }

  Widget _buildHomeTab() {
    final s = widget.settings;
    final slides = _buildHeroSlides();
    final safeIndex = slides.isEmpty ? 0 : _heroIndex.clamp(0, slides.length - 1);
    final now = DateTime.now();
    final candidates = <String, EmbyMediaItem>{for (final item in [..._embyItems, ..._favorites]) item.id: item};
    final daily = candidates.values.toList()..shuffle(math.Random(now.year * 1000 + now.difference(DateTime(now.year)).inDays));

    final sections = <String, List<Widget>>{
        'resume': <Widget>[
        // 2. 继续播放（读取 Emby 服务器 Resume）
        if (_embyLoading && _resumeItems.isEmpty)
          SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(18, 20, 0, 0),
            child: MediaSkeleton(motion: s.springMotion))),
        if (_resumeItems.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(18, 22, 18, 10),
              child: Text('继续播放', style: TextStyle(color: _fgColor, fontSize: 18, fontWeight: FontWeight.w700)),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 186,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                itemCount: _resumeItems.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) {
                  final item = _resumeItems[i];
                  final img = item.hasBackdrop
                      ? EmbyService.backdropImageUrl(s.embyServerUrl, item.id)
                      : EmbyService.imageUrl(s.embyServerUrl, item.id);
                  final remaining = ((item.runTimeTicks - item.playbackPositionTicks) / 600000000).ceil();
                  return GestureDetector(
                    onTap: () => _playResume(item),
                    child: SizedBox(
                      width: 242,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: AspectRatio(
                              aspectRatio: 16 / 9,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Image.network(img, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: const Color(0xFF181B2A))),
                                  Center(child: Container(
                                    width: 38, height: 38,
                                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.58), shape: BoxShape.circle,
                                      border: Border.all(color: Colors.white54)),
                                    child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 24),
                                  )),
                                  Positioned(
                                    left: 0,
                                    right: 0,
                                    bottom: 0,
                                    child: LinearProgressIndicator(
                                      value: item.progressFraction,
                                      minHeight: 3,
                                      backgroundColor: Colors.white24,
                                      valueColor: const AlwaysStoppedAnimation(Color(0xFF6B5BFF)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(item.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: _fgColor, fontSize: 13.5, fontWeight: FontWeight.w700)),
                          Text(item.episodeCode.isNotEmpty ? '${item.episodeCode} · ${item.name}' : item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: _subFgColor, fontSize: 11.5)),
                          if (remaining > 0 && item.runTimeTicks > 0)
                            Text('剩余 $remaining 分钟', style: TextStyle(color: _subFgColor, fontSize: 11)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
        ],
        'daily': <Widget>[
        if (daily.isNotEmpty) ...[
          SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(18, 18, 18, 10), child: Row(children: [
            Text('每日放映厅', style: TextStyle(color: _fgColor, fontSize: 18, fontWeight: FontWeight.w700)),
            const Spacer(), Text('每天更新', style: TextStyle(color: _subFgColor, fontSize: 12)),
          ]))),
          SliverToBoxAdapter(child: SizedBox(height: 124, child: ListView.separated(
            scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 18),
            itemCount: math.min(6, daily.length), separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final item = daily[i];
              final image = item.hasBackdrop ? EmbyService.backdropImageUrl(s.embyServerUrl, item.id) : EmbyService.imageUrl(s.embyServerUrl, item.id);
              return BounceTap(enabled: s.springMotion, onTap: () => _openDetail(item), child: SizedBox(width: 176,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  ClipRRect(borderRadius: BorderRadius.circular(14), child: AspectRatio(aspectRatio: 16 / 9,
                    child: Image.network(image, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF252638))))),
                  const SizedBox(height: 5), Text(item.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: _fgColor, fontWeight: FontWeight.w600, fontSize: 13)),
                ])));
            },
          ))),
        ],
        ],
        'calendar': <Widget>[
        // 1. Bangumi 周历（每周单独一个集合，封面随机抽取当日新番）
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
            child: Row(
              children: [
                Text('Bangumi 周历', style: TextStyle(color: _fgColor, fontSize: 18, fontWeight: FontWeight.w700)),
                const Spacer(),
                TextButton.icon(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => WatchCalendarPage(settings: s, library: _embyItems))),
                  icon: const Icon(Icons.calendar_month_outlined, size: 18), label: const Text('查看日历')),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 126,
            child: (_bgmError != null && _days.isEmpty)
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: LiquidGlassBox(
                      borderRadius: BorderRadius.circular(18),
                      blur: 20,
                      tint: const Color(0x80181D32),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Row(
                        children: [
                          const Icon(Icons.cloud_off_rounded, color: Color(0xFFF59E0B), size: 22),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Bangumi 加载失败：$_bgmError',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.4),
                            ),
                          ),
                          const SizedBox(width: 10),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF6B5BFF),
                              foregroundColor: Colors.white,
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: _loadBangumi,
                            child: const Text('重试', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              itemCount: _days.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final d = _days[i];
                final cover = _weekdayCoverCache[d.weekdayId] ?? '';
                final isToday = d.weekdayId == DateTime.now().weekday;
                return BounceTap(
                  enabled: s.springMotion,
                  onTap: () => _openWeekdayPage(d),
                  child: Container(
                    width: 104,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isToday ? const Color(0xFF6B5BFF) : Colors.white.withValues(alpha: 0.14),
                        width: isToday ? 1.5 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (cover.isNotEmpty)
                          Image.network(cover, fit: BoxFit.cover)
                        else
                          Container(color: const Color(0xFF181B2A)),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Color(0xD9000000)],
                            ),
                          ),
                        ),
                        Positioned(
                          left: 10,
                          right: 8,
                          bottom: 10,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isToday ? '今天 · ${d.label.replaceFirst('星期', '周')}' : d.label,
                                style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800),
                              ),
                              Text('${d.items.length} 部新番', style: const TextStyle(color: Colors.white70, fontSize: 10.5)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        ],
        'shelves': <Widget>[
        // 3. 服务器合集横向海报书架（参考图 1：标题 + 全部 > + 竖版海报/评分/真实集数/年份）
        if (_views.isNotEmpty) ...[
          for (final v in _views)
            SliverToBoxAdapter(
              child: EmbyCollectionShelf(
                view: v,
                settings: s,
                onViewAll: () => _openViewCollection(v),
                onSelectItem: (item) => _openDetail(item, heroTag: ('shelf', v.id, item.id)),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 118)),
        ] else
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ],
    };

    return ArtworkAccent(url: slides.isEmpty ? '' : slides[safeIndex].imageUrl, builder: (context, ambient) => CustomScrollView(
      slivers: [
        // 顶部全屏动漫海报轮播 Hero（支持来源与数量设置、自动轮播、指示器）
        SliverToBoxAdapter(
          child: SizedBox(
            height: (MediaQuery.sizeOf(context).height * [0.38, 0.49, 0.58][HomeLayout.instance.density]).clamp(300.0, 500.0),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (slides.isEmpty && (_bgmLoading || _embyLoading))
                  MediaSkeleton(motion: s.springMotion, hero: true)
                else if (slides.isEmpty)
                  Container(
                    color: const Color(0xFF141826),
                    alignment: Alignment.center,
                    child: const Text(
                      '暂无可轮播海报\n请在「我的 → 首页轮播设置」调整来源或连接 Emby',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white54, fontSize: 13.5, height: 1.5),
                    ),
                  )
                else
                  PageView.builder(
                    controller: _heroController,
                    itemCount: slides.length,
                    onPageChanged: (idx) => setState(() => _heroIndex = idx),
                    itemBuilder: (_, i) {
                      final slide = slides[i];
                      final resume = slide.embyItem == null ? null : _resumeItems.where(
                        (e) => e.id == slide.embyItem!.id || e.seriesId == slide.embyItem!.id,
                      ).firstOrNull;
                      return ArtworkAccent(url: slide.imageUrl, onDarkSurface: true, builder: (context, accent) => GestureDetector(
                        onTap: () {
                          if (slide.embyItem != null) {
                            _openDetail(slide.embyItem!);
                          } else if (slide.bangumiItem != null) {
                            _showHeroBangumiSheet(slide.bangumiItem!);
                          }
                        },
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (slide.imageUrl.isNotEmpty)
                              ...[
                                ClipRect(child: ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                                  child: Image.network(slide.imageUrl, fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF141826))))),
                                Positioned.fill(bottom: 78, child: _HeroParallax(controller: _heroController, index: i,
                                  enabled: HomeLayout.instance.parallax && s.springMotion, child: ArtworkZoom(key: ValueKey(slide.imageUrl), motion: s.springMotion,
                                  child: Image.network(slide.imageUrl, fit: BoxFit.contain,
                                    errorBuilder: (_, __, ___) => const SizedBox.shrink())))),
                              ]
                            else
                              Container(color: const Color(0xFF141826)),
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  stops: [0.0, 0.30, 0.62, 1.0],
                                  colors: [
                                    Color(0x770A0C14),
                                    Color(0x220A0C14),
                                    Color(0xE60A0C14),
                                    Color(0xFF0A0C14),
                                  ],
                                ),
                              ),
                            ),
                            IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(
                              gradient: LinearGradient(begin: Alignment.bottomLeft, end: Alignment.topRight,
                                colors: [accent.withValues(alpha: 0.12), Colors.transparent, Colors.transparent]),
                            ))),
                            Positioned(
                              left: 20,
                              right: 20,
                              bottom: 26,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('FEATURED  /  推荐',
                                    style: const TextStyle(color: Colors.white, fontSize: 10,
                                      fontWeight: FontWeight.w700, letterSpacing: 1.8)),
                                  const SizedBox(height: 8),
                                  MediaReveal(key: ValueKey('title_' + slide.imageUrl), motion: s.springMotion, child: MediaLogoTitle(
                                    tmdbApiKey: s.tmdbApiKey,
                                    title: slide.title,
                                    altTitle: slide.altTitle,
                                    fallbackLogoUrl: slide.fallbackLogoUrl,
                                    preferMovie: slide.preferMovie,
                                    maxHeight: 60,
                                    maxWidth: 270,
                                    alignment: Alignment.centerLeft,
                                    fallbackStyle: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 27,
                                      fontWeight: FontWeight.w800,
                                      shadows: [Shadow(color: Colors.black87, blurRadius: 12)],
                                    ),
                                  )),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    alignment: WrapAlignment.start,
                                    children: [
                                      for (final g in slide.genres.take(3))
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(alpha: 0.16),
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: Text(g, style: const TextStyle(color: Colors.white, fontSize: 10.5)),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    slide.overview.trim().isNotEmpty
                                        ? slide.overview.trim()
                                        : '点击查看详情与简介',
                                    maxLines: 1,
                                    textAlign: TextAlign.start,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.45),
                                  ),
                                  const SizedBox(height: 8),
                                  MediaReveal(key: ValueKey('actions_' + slide.imageUrl), motion: s.springMotion, delay: .22,
                                    child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                                  if (resume != null) FilledButton.icon(
                                    style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.black,
                                      minimumSize: const Size(0, 36)),
                                    onPressed: () => _playResume(resume),
                                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                                    label: Text('继续播放 ${resume.episodeCode}'),
                                  ),
                                  FilledButton.icon(
                                    style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF151824),
                                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                      minimumSize: const Size(0, 36)),
                                    onPressed: () {
                                      if (slide.embyItem != null) { _openDetail(slide.embyItem!); }
                                      else if (slide.bangumiItem != null) { _showHeroBangumiSheet(slide.bangumiItem!); }
                                    },
                                    icon: const Icon(Icons.info_outline_rounded, size: 17),
                                    label: Text(slide.embyItem != null ? '查看详情' : '番剧简介'),
                                  ),
                                  ])),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ));
                    },
                  ),
                // 顶部悬浮控制栏
                SafeArea(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      child: Row(
                        children: [
                          if (!widget.embedded) ...[
                            _CircleBlurBtn(
                              icon: Icons.arrow_back_ios_new_rounded,
                              onTap: () => Navigator.of(context).pop(),
                            ),
                            const SizedBox(width: 10),
                          ],
                          GestureDetector(
                            onTap: () => setState(() => _tab = 2),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: BackdropFilter(
                                filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.36),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.dns_rounded,
                                        size: 14,
                                        color: s.hasEmbyConfig ? const Color(0xFF4ADE80) : Colors.white54,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        s.hasEmbyConfig ? 'Emby' : '未连接',
                                        style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const Spacer(),
                          PopupMenuButton<int>(
                            tooltip: '首页操作', icon: const Icon(Icons.more_horiz_rounded, color: Colors.white),
                            style: IconButton.styleFrom(backgroundColor: const Color(0xB01A2030)),
                            onSelected: (value) async {
                              if (value == 0) {
                                await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WatchPlanPage(settings: s)));
                              } else if (value == 1) {
                                await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const HomeLayoutPage()));
                                if (mounted) setState(() {});
                              } else if (value == 2) {
                                _loadBangumi(); _loadEmbyAll();
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 0, child: ListTile(leading: Icon(Icons.playlist_play_rounded), title: Text('观看计划'))),
                              PopupMenuItem(value: 1, child: ListTile(leading: Icon(Icons.tune_rounded), title: Text('首页布局'))),
                              PopupMenuItem(value: 2, child: ListTile(leading: Icon(Icons.refresh_rounded), title: Text('刷新片库'))),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // 底部胶囊圆点指示器
                if (slides.length > 1)
                  Positioned(
                    bottom: 6,
                    left: 0,
                    right: 0,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(slides.length, (i) {
                        final active = i == safeIndex;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 240),
                          curve: Curves.easeOutCubic,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: active ? 18 : 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: active
                                ? Colors.white
                                : Colors.white.withValues(alpha: 0.34),
                            borderRadius: BorderRadius.circular(999),
                          ),
                        );
                      }),
                    ),
                  ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(child: AnimatedContainer(
          duration: s.springMotion && !MediaQuery.disableAnimationsOf(context) ? const Duration(milliseconds: 400) : Duration.zero,
          height: 24, decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [ambient.withValues(alpha: 0.18), _pageBg])),
        )),
        for (final section in HomeLayout.instance.effectiveOrder(now, hasResume: _resumeItems.isNotEmpty)) ...sections[section]!,
        const SliverToBoxAdapter(child: SizedBox(height: 20)),
      ],
    ));
  }

  /* ================= 图 2：收藏 ================= */
  Widget _buildFavoritesTab() {
    final s = widget.settings;
    final list = _favorites.isNotEmpty ? _favorites : _embyItems;
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
            child: Row(
              children: [
                if (!widget.embedded) ...[
                  _CircleBlurBtn(icon: Icons.arrow_back_ios_new_rounded, onTap: () => Navigator.of(context).pop()),
                  const SizedBox(width: 12),
                ],
                Text(_favorites.isNotEmpty ? '收藏' : '全部片库', style: TextStyle(color: _fgColor, fontSize: 22, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
          Expanded(
            child: _embyLoading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFFA394FF)))
                : list.isEmpty
                    ? Center(
                        child: Text(
                          s.hasEmbyConfig ? '暂无收藏内容' : '请先在「服务器」页连接 Emby',
                          style: TextStyle(color: _subFgColor),
                        ),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 114),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 14,
                          crossAxisSpacing: 10,
                          childAspectRatio: 0.62,
                        ),
                        itemCount: list.length,
                        itemBuilder: (_, i) {
                          final item = list[i];
                          return GestureDetector(
                            onTap: () => _openDetail(item),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        Image.network(
                                          EmbyService.imageUrl(s.embyServerUrl, item.id),
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => Container(color: const Color(0xFF181B2A)),
                                        ),
                                        if (item.communityRating > 0)
                                          Positioned(
                                            top: 6,
                                            left: 6,
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.black.withValues(alpha: 0.72),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                item.communityRating.toStringAsFixed(1),
                                                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                                              ),
                                            ),
                                          ),
                                        if (item.episodeCount > 0)
                                          Positioned(
                                            bottom: 6,
                                            left: 6,
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.black.withValues(alpha: 0.72),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                '${item.episodeCount} 集',
                                                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                  Text(item.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: _fgColor, fontSize: 12, fontWeight: FontWeight.w600)),
                                if (item.productionYear > 0)
                                    Text('${item.productionYear}', style: TextStyle(color: _subFgColor, fontSize: 10.5)),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  /* ================= 图 3：服务器 ================= */
  Widget _buildServersTab() {
    final s = widget.settings;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 114),
        children: [
          Row(
            children: [
              if (!widget.embedded || widget.serverOnly)
                _CircleBlurBtn(icon: Icons.arrow_back_ios_new_rounded, onTap: () => Navigator.of(context).pop()),
              const SizedBox(width: 12),
              Text('服务器', style: TextStyle(color: _fgColor, fontSize: 22, fontWeight: FontWeight.w800)),
              const Spacer(),
              _CircleBlurBtn(icon: Icons.add_rounded, onTap: _showEmbyConnectDialog),
            ],
          ),
          const SizedBox(height: 20),
          if (s.hasEmbyConfig)
            GestureDetector(
              onTap: _showEmbyConnectDialog,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: const LinearGradient(colors: [Color(0xFF1F2B24), Color(0xFF151924)]),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.dns_rounded, color: Color(0xFF4ADE80), size: 22),
                        const SizedBox(width: 8),
                        const Text('Emby', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                        const SizedBox(width: 6),
                        Container(width: 7, height: 7, decoration: const BoxDecoration(color: Color(0xFF4ADE80), shape: BoxShape.circle)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _pingMs >= 0 ? '$_pingMs ms' : '待检测',
                      style: const TextStyle(color: Color(0xFFFACC15), fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(s.embyServerUrl, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                    const SizedBox(height: 8),
                    Text('${_embyItems.length} 部剧集/电影 · ${_views.length} 个合集', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  ],
                ),
              ),
            )
          else
            GestureDetector(
              onTap: _showEmbyConnectDialog,
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFF151926),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.add_circle_outline_rounded, color: Color(0xFFA394FF), size: 38),
                    SizedBox(height: 10),
                    Text('添加 Emby 服务器', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  /* ================= 图 4：我的 / 播放器设置整合 ================= */
  Widget _buildProfileSettingsTab() {
    final s = widget.settings;
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: s,
        builder: (c, __) {
          final isDark = Theme.of(c).brightness == Brightness.dark;
          final fg = isDark ? Colors.white : const Color(0xFF111827);
          final sub = isDark ? Colors.white54 : const Color(0xFF6B7280);
          final div = isDark ? Colors.white12 : const Color(0x14000000);
          final chev = isDark ? Colors.white38 : const Color(0xFF9CA3AF);

          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 114),
            children: [
              Row(
                children: [
                  if (!widget.embedded)
                    _CircleBlurBtn(icon: Icons.arrow_back_ios_new_rounded, onTap: () => Navigator.of(context).pop()),
                  const SizedBox(width: 12),
                  Text('我的', style: TextStyle(color: fg, fontSize: 22, fontWeight: FontWeight.w800)),
                ],
              ),
              const SizedBox(height: 16),
              LiquidGlassBox(
                borderRadius: BorderRadius.circular(22),
                tint: isDark ? const Color(0x80161B2E) : const Color(0xE8FFFFFF),
                borderOpacity: isDark ? 0.24 : 0.65,
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: isDark ? const Color(0xFF282E4A) : const Color(0xFFEEF2FF),
                      child: Icon(Icons.person_rounded, color: isDark ? Colors.white : const Color(0xFF4F46E5)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text('IRinsho', style: TextStyle(color: fg, fontSize: 18, fontWeight: FontWeight.w800)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white.withValues(alpha: 0.10) : const Color(0xFFEEF2F7),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        s.hasEmbyConfig ? 'Emby 已连接' : '离线模式',
                        style: TextStyle(color: isDark ? Colors.white70 : const Color(0xFF374151), fontSize: 11.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.only(left: 6, bottom: 8),
                child: Text('播放设置', style: TextStyle(color: sub, fontSize: 12.5, fontWeight: FontWeight.w600)),
              ),
              _SettingGroupCard(
                children: [
                  ListTile(
                    leading: const _BlueIconBadge(icon: Icons.auto_fix_high_rounded),
                    title: Text('画面增强（Anime4K / HDR）', style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      '超分：${s.animeSrLabel} · HDR：${s.sdrToHdrLabel}',
                      style: TextStyle(color: sub, fontSize: 12),
                    ),
                    trailing: Icon(Icons.chevron_right_rounded, color: chev),
                    onTap: () => showModalBottomSheet<void>(
                      context: context,
                      backgroundColor: Colors.transparent,
                      builder: (ctx) => ListenableBuilder(
                        listenable: s,
                        builder: (sc, __) {
                          final sd = Theme.of(sc).brightness == Brightness.dark;
                          final sfg = sd ? Colors.white : const Color(0xFF111827);
                          final ssub = sd ? Colors.white70 : const Color(0xFF4B5563);
                          final sBg = sd ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFEEF1F7);
                          return SafeArea(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: LiquidGlassBox(
                                borderRadius: BorderRadius.circular(24),
                                blur: 28,
                                tint: sd ? const Color(0xC8121626) : const Color(0xF2FFFFFF),
                                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('画面增强默认配置', style: TextStyle(color: sfg, fontSize: 17, fontWeight: FontWeight.w800)),
                                    const SizedBox(height: 12),
                                    Text('Anime4K（锐利线条复原）', style: TextStyle(color: ssub, fontSize: 13, fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        for (int i = 0; i <= 4; i++)
                                          ChoiceChip(
                                            label: Text(AppSettings.animeSrLabelFor(i)),
                                            selected: s.animeSrTier == i,
                                            showCheckmark: false,
                                            selectedColor: const Color(0xFF3B82F6),
                                            backgroundColor: sBg,
                                            labelStyle: TextStyle(
                                              color: s.animeSrTier == i ? Colors.white : ssub,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                            side: BorderSide.none,
                                            onSelected: (_) => s.setAnimeSrTier(i),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    Text('SDR 转 HDR', style: TextStyle(color: ssub, fontSize: 13, fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        for (int i = 0; i <= 3; i++)
                                          ChoiceChip(
                                            label: Text(AppSettings.sdrToHdrLabelFor(i)),
                                            selected: s.sdrToHdrTier == i,
                                            showCheckmark: false,
                                            selectedColor: const Color(0xFF2563EB),
                                            backgroundColor: sBg,
                                            labelStyle: TextStyle(
                                              color: s.sdrToHdrTier == i ? Colors.white : ssub,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                            side: BorderSide.none,
                                            onSelected: (_) => s.setSdrToHdrTier(i),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  Divider(height: 1, color: div),
                  ListTile(
                    leading: const _BlueIconBadge(icon: Icons.subtitles_rounded),
                    title: Text('字幕设置', style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      '字号 ${s.subFontSize.round()} · 描边 ${s.subBorderSize.toStringAsFixed(1)} · 位置 ${s.subPos.round()}%（无黑底）',
                      style: TextStyle(color: sub, fontSize: 12),
                    ),
                    trailing: Icon(Icons.chevron_right_rounded, color: chev),
                    onTap: _openSubtitleSettingsSheet,
                  ),
                  Divider(height: 1, color: div),
                  ListTile(
                    leading: const _BlueIconBadge(icon: Icons.view_carousel_rounded),
                    title: Text('首页轮播设置', style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      '来源：${s.carouselSourceLabel} · ${s.carouselCount} 张 · ${s.carouselIntervalSec} 秒/张',
                      style: TextStyle(color: sub, fontSize: 12),
                    ),
                    trailing: Icon(Icons.chevron_right_rounded, color: chev),
                    onTap: _openCarouselSettingsSheet,
                  ),
                  Divider(height: 1, color: div),
                  ListTile(
                    leading: const _BlueIconBadge(icon: Icons.contrast_rounded),
                    title: Text('外观主题', style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w600)),
                    subtitle: Text('切换黑白深浅外观或跟随系统', style: TextStyle(color: sub, fontSize: 12)),
                    trailing: SegmentedButton<ThemeMode>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      segments: const [
                        ButtonSegment(value: ThemeMode.light, label: Text('浅色', style: TextStyle(fontSize: 11))),
                        ButtonSegment(value: ThemeMode.dark, label: Text('深色', style: TextStyle(fontSize: 11))),
                        ButtonSegment(value: ThemeMode.system, label: Text('系统', style: TextStyle(fontSize: 11))),
                      ],
                      selected: {s.themeMode},
                      onSelectionChanged: (v) => s.setThemeMode(v.first),
                    ),
                  ),
                  Divider(height: 1, color: div),
                  SwitchListTile(
                    secondary: const _BlueIconBadge(icon: Icons.comment_rounded),
                    title: Text('默认开启弹幕', style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w600)),
                    value: s.danmakuEnabled,
                    onChanged: s.setDanmakuEnabled,
                  ),
                  Divider(height: 1, color: div),
                  SwitchListTile(
                    secondary: const _BlueIconBadge(icon: Icons.filter_list_rounded),
                    title: Text('Emby 仅检索动漫', style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w600)),
                    value: s.embyAnimeOnly,
                    onChanged: (v) async {
                      await s.setEmbyAnimeOnly(v);
                      _loadEmbyAll();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.only(left: 6, bottom: 8),
                child: Text('服务与数据（敏感值已加密显示）', style: TextStyle(color: sub, fontSize: 12.5, fontWeight: FontWeight.w600)),
              ),
              _SettingGroupCard(
                children: [
                  ListTile(
                    leading: const _BlueIconBadge(icon: Icons.image_search_rounded),
                    title: Text('TMDB API Key', style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      maskSecretValue(s.tmdbApiKey, emptyText: '未配置（简体中文优先，回退日语/英语/服务器）'),
                      style: TextStyle(color: sub, fontSize: 12),
                    ),
                    trailing: Icon(Icons.chevron_right_rounded, color: chev),
                    onTap: () => _editSingleValue(
                      'TMDB API Key',
                      s.tmdbApiKey,
                      isSecret: true,
                      onSave: (v) async {
                        TmdbService.clearMemoryCache();
                        await s.setTmdbApiKey(v);
                      },
                    ),
                  ),
                  Divider(height: 1, color: div),
                  ListTile(
                    leading: const _BlueIconBadge(icon: Icons.extension_rounded),
                    title: Text('Kazumi JSON 规则导入', style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      _kazumiRules.isEmpty
                          ? '未导入（支持自定义链接或粘贴 JSON）'
                          : '已导入 ${_kazumiRules.length} 条自定义规则',
                      style: TextStyle(color: sub, fontSize: 12),
                    ),
                    trailing: Icon(Icons.chevron_right_rounded, color: chev),
                    onTap: _openKazumiRulesSheet,
                  ),
                  Divider(height: 1, color: div),
                  ListTile(
                    leading: const _BlueIconBadge(icon: Icons.cloud_queue_rounded),
                    title: Text('自定义在线源 API', style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      maskSecretValue(s.customSourceUrl, emptyText: '未配置'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: sub, fontSize: 12),
                    ),
                    trailing: Icon(Icons.chevron_right_rounded, color: chev),
                    onTap: () => _editSingleValue(
                      '自定义在线源 API',
                      s.customSourceUrl,
                      isSecret: true,
                      onSave: s.setCustomSourceUrl,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  void _showHeroBangumiSheet(BangumiAnime a) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: LiquidGlassBox(
            borderRadius: BorderRadius.circular(24),
            blur: 28,
            tint: const Color(0xC8121626),
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.displayName, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                if (a.name.isNotEmpty && a.name != a.displayName) ...[
                  const SizedBox(height: 4),
                  Text(a.name, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                ],
                const SizedBox(height: 12),
                Text(
                  a.summary.trim().isNotEmpty ? a.summary.trim() : 'Bangumi 暂未收录该条目文字简介。',
                  style: const TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.58),
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('关闭')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openCarouselSettingsSheet() {
    final s = widget.settings;
    const sources = [
      (0, '混合（Emby 优先）'),
      (1, '仅 Emby 片库'),
      (2, '仅 Bangumi 新番'),
      (3, '仅 Emby 收藏'),
    ];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => ListenableBuilder(
        listenable: s,
        builder: (c, __) {
          final isDark = Theme.of(c).brightness == Brightness.dark;
          final fg = isDark ? Colors.white : const Color(0xFF111827);
          final sub = isDark ? Colors.white70 : const Color(0xFF4B5563);
          final chipBg = isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFEEF1F7);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: LiquidGlassBox(
                borderRadius: BorderRadius.circular(24),
                blur: 28,
                tint: isDark ? const Color(0xC8121626) : const Color(0xF0FFFFFF),
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('首页海报轮播设置', style: TextStyle(color: fg, fontSize: 17, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    Text('轮播来源', style: TextStyle(color: sub, fontSize: 13, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (code, label) in sources)
                          ChoiceChip(
                            label: Text(label),
                            selected: s.carouselSource == code,
                            showCheckmark: false,
                            selectedColor: const Color(0xFF3B82F6),
                            backgroundColor: chipBg,
                            labelStyle: TextStyle(
                              color: s.carouselSource == code ? Colors.white : sub,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                            side: BorderSide.none,
                            onSelected: (_) async {
                              await s.setCarouselSource(code);
                              if (mounted) {
                                setState(() => _heroIndex = 0);
                                if (_heroController.hasClients) _heroController.jumpToPage(0);
                              }
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (_views.isNotEmpty) ...[
                      Text('指定 Emby 合集作为轮播源', style: TextStyle(color: sub, fontSize: 13, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final v in _views)
                            ChoiceChip(
                              label: Text(v.name),
                              selected: s.carouselSource == 4 && s.carouselViewId == v.id,
                              showCheckmark: false,
                              selectedColor: const Color(0xFF2563EB),
                              backgroundColor: chipBg,
                              labelStyle: TextStyle(
                                color: (s.carouselSource == 4 && s.carouselViewId == v.id) ? Colors.white : sub,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                              side: BorderSide.none,
                              onSelected: (_) async {
                                await s.setCarouselView(id: v.id, name: v.name);
                                await _loadCarouselCollection(v.id);
                                if (mounted) {
                                  setState(() => _heroIndex = 0);
                                  if (_heroController.hasClients) _heroController.jumpToPage(0);
                                }
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                    Row(
                      children: [
                        Text('轮播数量', style: TextStyle(color: sub, fontSize: 13, fontWeight: FontWeight.w600)),
                        const Spacer(),
                        Text('${s.carouselCount} 张', style: const TextStyle(color: Color(0xFF3B82F6), fontSize: 13, fontWeight: FontWeight.w700)),
                      ],
                    ),
                    Slider(
                      value: s.carouselCount.toDouble(),
                      min: 3,
                      max: 10,
                      divisions: 7,
                      label: '${s.carouselCount}',
                      onChanged: (v) async {
                        await s.setCarouselCount(v.round());
                        if (mounted) setState(() => _heroIndex = 0);
                      },
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text('自动切换间隔', style: TextStyle(color: sub, fontSize: 13, fontWeight: FontWeight.w600)),
                        const Spacer(),
                        Text('${s.carouselIntervalSec} 秒', style: const TextStyle(color: Color(0xFF3B82F6), fontSize: 13, fontWeight: FontWeight.w700)),
                      ],
                    ),
                    Slider(
                      value: s.carouselIntervalSec.toDouble(),
                      min: 3,
                      max: 15,
                      divisions: 12,
                      label: '${s.carouselIntervalSec}s',
                      onChanged: (v) async {
                        await s.setCarouselIntervalSec(v.round());
                        _startHeroTimer();
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _openKazumiRulesSheet() {
    final urlCtrl = TextEditingController();
    final jsonCtrl = TextEditingController();
    bool busy = false;
    String? msg;
    bool isError = false;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, MediaQuery.of(ctx).viewInsets.bottom + 12),
            child: LiquidGlassBox(
              borderRadius: BorderRadius.circular(24),
              blur: 28,
              tint: const Color(0xCC121626),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 560),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text('Kazumi JSON 规则导入器', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                        const Spacer(),
                        if (_kazumiRules.isNotEmpty)
                          TextButton(
                            onPressed: busy
                                ? null
                                : () async {
                                    await KazumiRuleService.clearAll();
                                    if (!mounted) return;
                                    setState(() => _kazumiRules = const []);
                                    setSheet(() {
                                      msg = '已清空全部规则';
                                      isError = false;
                                    });
                                  },
                            child: const Text('清空', style: TextStyle(color: Color(0xFFEF4444), fontSize: 12.5)),
                          ),
                      ],
                    ),
                    const Text(
                      'App 不内置第三方站点地址；你可以自行输入规则 JSON 链接或粘贴规则内容导入。',
                      style: TextStyle(color: Colors.white54, fontSize: 11.5),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: urlCtrl,
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                            decoration: InputDecoration(
                              hintText: '粘贴 rules.json 链接（http/https）',
                              hintStyle: const TextStyle(color: Colors.white38, fontSize: 12.5),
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
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF3B82F6), foregroundColor: Colors.white),
                          onPressed: busy
                              ? null
                              : () async {
                                  setSheet(() {
                                    busy = true;
                                    msg = null;
                                  });
                                  try {
                                    final res = await KazumiRuleService.importFromUrl(urlCtrl.text);
                                    if (!mounted) return;
                                    setState(() => _kazumiRules = res.rules);
                                    setSheet(() {
                                      msg = '导入成功：新增 ${res.added} 条，更新 ${res.updated} 条'
                                          '${res.skipped > 0 ? '，跳过 ${res.skipped} 条' : ''}';
                                      isError = false;
                                      urlCtrl.clear();
                                    });
                                  } catch (e) {
                                    setSheet(() {
                                      msg = e.toString().replaceFirst('Exception: ', '').replaceFirst('FormatException: ', '');
                                      isError = true;
                                    });
                                  } finally {
                                    setSheet(() => busy = false);
                                  }
                                },
                          child: const Text('拉取', style: TextStyle(fontSize: 12.5)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: jsonCtrl,
                      maxLines: 3,
                      style: const TextStyle(color: Colors.white, fontSize: 12.5),
                      decoration: InputDecoration(
                        hintText: '或直接粘贴单条 Kazumi 规则 {...} / 数组 [...]',
                        hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.08),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.tonal(
                        onPressed: busy
                            ? null
                            : () async {
                                setSheet(() {
                                  busy = true;
                                  msg = null;
                                });
                                try {
                                  final res = await KazumiRuleService.importFromJsonString(jsonCtrl.text);
                                  if (!mounted) return;
                                  setState(() => _kazumiRules = res.rules);
                                  setSheet(() {
                                    msg = '导入成功：新增 ${res.added} 条，更新 ${res.updated} 条';
                                    isError = false;
                                    jsonCtrl.clear();
                                  });
                                } catch (e) {
                                  setSheet(() {
                                    msg = e.toString().replaceFirst('FormatException: ', '');
                                    isError = true;
                                  });
                                } finally {
                                  setSheet(() => busy = false);
                                }
                              },
                        child: Text(busy ? '处理中…' : '导入 JSON', style: const TextStyle(fontSize: 12.5)),
                      ),
                    ),
                    if (msg != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        msg!,
                        style: TextStyle(
                          color: isError ? const Color(0xFFEF4444) : const Color(0xFF4ADE80),
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Text(
                      '已导入规则（${_kazumiRules.length}）',
                      style: const TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    if (_kazumiRules.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('暂无已导入规则', style: TextStyle(color: Colors.white38, fontSize: 12)),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: _kazumiRules.length,
                          separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.white12),
                          itemBuilder: (_, i) {
                            final r = _kazumiRules[i];
                            return ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(r.name, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
                              subtitle: Text(
                                '${r.host}${r.useWebview ? ' · WebView' : ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white54, fontSize: 11),
                              ),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, color: Colors.white54, size: 18),
                                onPressed: () async {
                                  final updated = await KazumiRuleService.removeRule(r.name);
                                  if (!mounted) return;
                                  setState(() => _kazumiRules = updated);
                                  setSheet(() {});
                                },
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openSubtitleSettingsSheet() {
    final s = widget.settings;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => ListenableBuilder(
        listenable: s,
        builder: (_, __) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: LiquidGlassBox(
              borderRadius: BorderRadius.circular(24),
              blur: 28,
              tint: const Color(0xC2121626),
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text('字幕显示设置', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: s.resetSubtitleStyle,
                        icon: const Icon(Icons.restore_rounded, size: 16),
                        label: const Text('恢复默认'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '已默认强制透明背景（无黑底），仅保留清晰描边与微阴影',
                    style: TextStyle(color: Colors.white54, fontSize: 11.5),
                  ),
                  const SizedBox(height: 12),
                  _SettingSliderRow(
                    label: '字体大小',
                    valueText: '${s.subFontSize.round()}',
                    value: s.subFontSize,
                    min: 24,
                    max: 72,
                    onChanged: s.setSubFontSize,
                  ),
                  _SettingSliderRow(
                    label: '描边粗细',
                    valueText: s.subBorderSize.toStringAsFixed(1),
                    value: s.subBorderSize,
                    min: 0,
                    max: 6,
                    onChanged: s.setSubBorderSize,
                  ),
                  _SettingSliderRow(
                    label: '阴影偏移',
                    valueText: s.subShadowOffset.toStringAsFixed(1),
                    value: s.subShadowOffset,
                    min: 0,
                    max: 4,
                    onChanged: s.setSubShadowOffset,
                  ),
                  _SettingSliderRow(
                    label: '垂直位置',
                    valueText: '${s.subPos.round()}%',
                    value: s.subPos,
                    min: 60,
                    max: 100,
                    onChanged: s.setSubPos,
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('覆盖 ASS 原生特效样式', style: TextStyle(color: Colors.white, fontSize: 14)),
                    subtitle: const Text('关闭时完整保留 ASS 字体/特效，开启时统一套用上方参数', style: TextStyle(color: Colors.white54, fontSize: 11.5)),
                    value: s.subOverrideAss,
                    onChanged: s.setSubOverrideAss,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _editSingleValue(
    String title,
    String initial, {
    required Future<void> Function(String) onSave,
    bool isSecret = false,
  }) {
    final ctrl = TextEditingController(text: initial);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141826),
        title: Text(title, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
        content: isSecret
            ? SecretTextField(
                controller: ctrl,
                hasSavedValue: initial.trim().isNotEmpty,
                hintText: '输入 $title',
              )
            : TextField(controller: ctrl, style: const TextStyle(color: Colors.white, fontSize: 13.5)),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
          FilledButton(
            onPressed: () async {
              await onSave(ctrl.text);
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }
}

class _BlueIconBadge extends StatelessWidget {
  final IconData icon;

  const _BlueIconBadge({required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: const Color(0x283B82F6),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Icon(icon, color: const Color(0xFF60A5FA), size: 18),
    );
  }
}

class _SettingSliderRow extends StatelessWidget {
  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  const _SettingSliderRow({
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 13.5)),
            const Spacer(),
            Text(valueText, style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 12.5, fontWeight: FontWeight.w700)),
          ],
        ),
        Slider(value: value.clamp(min, max), min: min, max: max, onChanged: onChanged),
      ],
    );
  }
}

/* ---------------- 可拖动液态玻璃 4 栏 Dock（透镜放大 + 镜面反射） ---------------- */
class _AnimeDock extends StatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onChanged;

  const _AnimeDock({required this.currentIndex, required this.onChanged});

  @override
  State<_AnimeDock> createState() => _AnimeDockState();
}

class _AnimeDockState extends State<_AnimeDock> {
  bool _dragging = false;
  double? _dragFrac; // 0..1
  int _hoverIndex = 0;

  static const _items = [
    (Icons.explore_outlined, Icons.explore_rounded, '首页'),
    (Icons.collections_bookmark_outlined, Icons.collections_bookmark_rounded, '收藏'),
    (Icons.dns_outlined, Icons.dns_rounded, '服务器'),
    (Icons.person_outline_rounded, Icons.person_rounded, '我的'),
  ];

  int _indexFromFrac(double frac) =>
      (frac * _items.length).floor().clamp(0, _items.length - 1);

  void _updatePointer(double localX, double width) {
    if (width <= 0) return;
    final frac = (localX / width).clamp(0.0, 0.9999);
    final idx = _indexFromFrac(frac);
    if (idx != _hoverIndex) {
      HapticFeedback.selectionClick();
    }
    setState(() {
      _dragging = true;
      _dragFrac = frac;
      _hoverIndex = idx;
    });
  }

  @override
  Widget build(BuildContext context) {
    final activeIdx = _dragging ? _hoverIndex : widget.currentIndex;
    final centerFrac = _dragging && _dragFrac != null
        ? _dragFrac!
        : (widget.currentIndex + 0.5) / _items.length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalW = constraints.maxWidth;
        final slotW = (totalW - 12) / _items.length;
        final indicatorLeft = 6 + (centerFrac * _items.length - 0.5).clamp(0.0, _items.length - 1.0) * slotW;

        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) => _updatePointer(e.localPosition.dx, totalW),
          onPointerMove: (e) => _updatePointer(e.localPosition.dx, totalW),
          onPointerUp: (_) {
            if (_dragging) {
              widget.onChanged(_hoverIndex);
            }
            setState(() {
              _dragging = false;
              _dragFrac = null;
            });
          },
          onPointerCancel: (_) {
            setState(() {
              _dragging = false;
              _dragFrac = null;
            });
          },
          child: LiquidGlassBox(
            borderRadius: BorderRadius.circular(999),
            blur: 26,
            tint: const Color(0x88141828),
            borderOpacity: _dragging ? 0.55 : 0.30,
            child: SizedBox(
              height: 58,
              child: Stack(
                children: [
                  // 滑动高光胶囊指示器
                  AnimatedPositioned(
                    duration: _dragging ? Duration.zero : const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    left: indicatorLeft + 2,
                    top: 5,
                    bottom: 5,
                    width: slotW - 4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Colors.white.withValues(alpha: _dragging ? 0.28 : 0.18),
                            const Color(0xFF3B82F6).withValues(alpha: _dragging ? 0.22 : 0.12),
                          ],
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: _dragging ? 0.42 : 0.18),
                          width: 0.9,
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      children: List.generate(_items.length, (i) {
                        final active = i == activeIdx;
                        final (idleIcon, activeIcon, _) = _items[i];
                        final itemFrac = (i + 0.5) / _items.length;
                        final dist = (itemFrac - centerFrac).abs();
                        final lensScale = _dragging
                            ? (1.28 - (dist * 1.1).clamp(0.0, 0.28))
                            : (active ? 1.08 : 1.0);
                        return Expanded(
                          child: Center(
                            child: AnimatedScale(
                              scale: lensScale,
                              duration: _dragging ? const Duration(milliseconds: 60) : const Duration(milliseconds: 220),
                              curve: Curves.easeOutBack,
                              child: Icon(
                                active ? activeIcon : idleIcon,
                                color: active ? const Color(0xFF60A5FA) : Colors.white70,
                                size: 24,
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HeroParallax extends StatelessWidget {
  final PageController controller;
  final int index;
  final bool enabled;
  final Widget child;
  const _HeroParallax({required this.controller, required this.index, required this.enabled, required this.child});
  @override
  Widget build(BuildContext context) {
    if (!enabled || MediaQuery.disableAnimationsOf(context)) return child;
    return ClipRect(child: AnimatedBuilder(animation: controller, child: child, builder: (_, child) {
      final page = controller.hasClients && controller.position.hasContentDimensions ? controller.page ?? index.toDouble() : index.toDouble();
      return Transform.translate(offset: Offset(((index - page) * 14).clamp(-14.0, 14.0), 0), child: child);
    }));
  }
}

class _AnimeTabButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _AnimeTabButton({required this.label, required this.icon, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 200);
    final color = selected ? p.accentLight : p.ink2;
    return Semantics(selected: selected, button: true, child: InkWell(
      borderRadius: BorderRadius.circular(16), onTap: onTap, child: AnimatedContainer(
        duration: duration, margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(color: selected ? p.accent.withValues(alpha: .15) : Colors.transparent,
          borderRadius: BorderRadius.circular(16)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: color, size: 20), const SizedBox(height: 2),
          FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: TextStyle(color: color, fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500))),
        ]),
      ),
    ));
  }
}

class _CircleBlurBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _CircleBlurBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return LiquidGlassCircleButton(
      icon: icon,
      onTap: onTap,
      size: 38,
      iconSize: 18,
      blur: 18,
    );
  }
}

class _SettingGroupCard extends StatelessWidget {
  final List<Widget> children;

  const _SettingGroupCard({required this.children});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return LiquidGlassBox(
      borderRadius: BorderRadius.circular(20),
      tint: isDark ? const Color(0x7A151A2C) : const Color(0xDEFFFFFF),
      blur: 22,
      borderOpacity: isDark ? 0.24 : 0.65,
      child: Column(children: children),
    );
  }
}

/* ---------------- 对应星期新番播出页面 ---------------- */
class _BangumiWeekdayPage extends StatefulWidget {
  final BangumiDay day;
  final Map<int, int> watched;
  final AppSettings settings;
  final Future<void> Function(int id, int ep) onUpdateWatched;

  const _BangumiWeekdayPage({
    required this.day,
    required this.watched,
    required this.settings,
    required this.onUpdateWatched,
  });

  @override
  State<_BangumiWeekdayPage> createState() => _BangumiWeekdayPageState();
}

class _BangumiWeekdayPageState extends State<_BangumiWeekdayPage> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0C14),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text('${widget.day.label} · 新番播出', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
      ),
      body: GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 14,
          crossAxisSpacing: 12,
          childAspectRatio: 0.66,
        ),
        itemCount: widget.day.items.length,
        itemBuilder: (_, i) {
          final a = widget.day.items[i];
          final ep = widget.watched[a.id] ?? 0;
          return GestureDetector(
            onTap: () => _showBangumiDetailSheet(a, ep),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (a.imageUrl.isNotEmpty) Image.network(a.imageUrl, fit: BoxFit.cover),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.4, 1.0],
                        colors: [Colors.transparent, Color(0xE0000000)],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.68), borderRadius: BorderRadius.circular(999)),
                      child: Text(
                        a.airDate.isNotEmpty ? '更新：${a.airDate}' : widget.day.label,
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 10,
                    right: 10,
                    bottom: 10,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MediaLogoTitle(
                          tmdbApiKey: widget.settings.tmdbApiKey,
                          title: a.displayName,
                          altTitle: a.name,
                          maxHeight: 34,
                          maxWidth: 140,
                          fallbackStyle: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text(ep > 0 ? '看到第 $ep 集' : '点击看简介', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                            const Spacer(),
                            GestureDetector(
                              onTap: () async {
                                await widget.onUpdateWatched(a.id, ep + 1);
                                setState(() {});
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(color: const Color(0xFF6B5BFF), borderRadius: BorderRadius.circular(999)),
                                child: const Text('+1 集', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700)),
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
          );
        },
      ),
    );
  }

  void _showBangumiDetailSheet(BangumiAnime a, int ep) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Container(
          constraints: const BoxConstraints(maxHeight: 540),
          decoration: const BoxDecoration(
            color: Color(0xFF12172B),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 92,
                        height: 128,
                        child: a.imageUrl.isNotEmpty
                            ? Image.network(a.imageUrl, fit: BoxFit.cover)
                            : Container(color: const Color(0xFF1F2640)),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          MediaLogoTitle(
                            tmdbApiKey: widget.settings.tmdbApiKey,
                            title: a.displayName,
                            altTitle: a.name,
                            maxHeight: 48,
                            maxWidth: 200,
                            fallbackStyle: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 6),
                          if (a.name.isNotEmpty && a.name != a.displayName)
                            Text(a.name, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(999)),
                                child: Text(widget.day.label, style: const TextStyle(color: Colors.white, fontSize: 11)),
                              ),
                              if (a.airDate.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(999)),
                                  child: Text('开播 ${a.airDate}', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                                ),
                              if (a.score > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: const Color(0xFFF5C518), borderRadius: BorderRadius.circular(999)),
                                  child: Text('评分 ${a.score.toStringAsFixed(1)}', style: const TextStyle(color: Colors.black, fontSize: 11, fontWeight: FontWeight.w800)),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('简介', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text(
                  a.summary.trim().isNotEmpty ? a.summary.trim() : 'Bangumi 暂未收录该番剧的文字简介。',
                  style: const TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.58),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF6B5BFF), foregroundColor: Colors.white),
                        onPressed: () async {
                          await widget.onUpdateWatched(a.id, ep + 1);
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          if (mounted) setState(() {});
                        },
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(ep > 0 ? '看到第 ${ep + 1} 集' : '标记已看第 1 集'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/* ---------------- 服务器分类合集浏览页 ---------------- */
class _EmbyCollectionPage extends StatelessWidget {
  final EmbyView view;
  final AppSettings settings;
  final ValueChanged<EmbyMediaItem> onSelect;

  const _EmbyCollectionPage({
    required this.view,
    required this.settings,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0C14),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(view.name, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
      ),
      body: FutureBuilder<List<EmbyMediaItem>>(
        future: EmbyService.fetchLibrary(
          serverUrl: settings.embyServerUrl,
          apiKey: settings.embyApiKey,
          userId: settings.embyUserId,
          animeOnly: false,
          parentId: view.id,
        ),
        builder: (_, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: Color(0xFFA394FF)));
          }
          final items = snap.data ?? const [];
          return GridView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 14,
              crossAxisSpacing: 10,
              childAspectRatio: 0.62,
            ),
            itemCount: items.length,
            itemBuilder: (_, i) {
              final item = items[i];
              return GestureDetector(
                onTap: () => onSelect(item),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          EmbyService.imageUrl(settings.embyServerUrl, item.id),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(color: const Color(0xFF181B2A)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(item.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/* ---------------- 统一搜索弹层（Emby / Bangumi / 直链） ---------------- */
class _UnifiedSearchSheet extends StatefulWidget {
  final AppSettings settings;
  final ValueChanged<EmbyMediaItem> onSelectEmby;

  const _UnifiedSearchSheet({required this.settings, required this.onSelectEmby});

  @override
  State<_UnifiedSearchSheet> createState() => _UnifiedSearchSheetState();
}

class _UnifiedSearchSheetState extends State<_UnifiedSearchSheet> {
  final _ctrl = TextEditingController();
  List<String> _history = const [];
  int _sourceFilter = 0;
  bool _gridResults = true;

  @override
  void initState() {
    super.initState();
    _readHistory();
  }

  Future<void> _readHistory() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) setState(() => _history = prefs.getStringList('anime_search_history') ?? const []);
  }

  Future<void> _remember(String query) async {
    if (Uri.tryParse(query)?.hasScheme ?? false) return;
    final prefs = await SharedPreferences.getInstance();
    final entries = [query, ...?prefs.getStringList('anime_search_history')?.where((e) => e != query)].take(12).toList();
    await prefs.setStringList('anime_search_history', entries);
    if (mounted) setState(() => _history = entries);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }
  List<EmbyMediaItem> _embyHits = const [];
  List<BangumiAnime> _bgmHits = const [];
  String? _embyErr;
  String? _bgmErr;
  bool _busy = false;

  Future<void> _search() async {
    final q = _ctrl.text.trim();
    if (q.isEmpty || _busy) return;

    if (CustomSourceService.isDirectStreamUrl(q)) {
      Navigator.of(context).pop();
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PlayerPage(
            itemId: 'direct_${q.hashCode}',
            title: q.split('/').last.split('?').first,
            streamUrl: q,
            settings: widget.settings,
          ),
        ),
      );
      return;
    }

    setState(() {
      _busy = true;
      _embyErr = null;
      _bgmErr = null;
    });
    FocusScope.of(context).unfocus();
    try { await _remember(q); } catch (_) { /* Search still works without local storage. */ }
    if (!mounted) return;

    List<EmbyMediaItem> embyRes = const [];
    List<BangumiAnime> bgmRes = const [];
    String? eErr;
    String? bErr;

    await Future.wait([
      () async {
        if (!widget.settings.hasEmbyConfig) return;
        try {
          embyRes = await EmbyService.fetchLibrary(
            serverUrl: widget.settings.embyServerUrl,
            apiKey: widget.settings.embyApiKey,
            userId: widget.settings.embyUserId,
            animeOnly: false,
            searchTerm: q,
          );
        } catch (e) {
          eErr = e.toString().replaceFirst('Exception: ', '');
        }
      }(),
      () async {
        try {
          bgmRes = await BangumiService.searchSubjects(q);
        } catch (e) {
          bErr = e.toString().replaceFirst('Exception: ', '');
        }
      }(),
    ]);

    if (!mounted) return;
    setState(() {
      _embyHits = embyRes;
      _bgmHits = bgmRes;
      _embyErr = eErr;
      _bgmErr = bErr;
      _busy = false;
    });
  }

  bool _searched = false;

  void _showBangumi(BangumiAnime a) {
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF141826),
      title: Text(a.displayName, style: const TextStyle(color: Colors.white)),
      content: SingleChildScrollView(child: Text(
        a.summary.trim().isNotEmpty ? a.summary.trim() : 'Bangumi 暂未收录该条目简介。',
        style: const TextStyle(color: Colors.white70, height: 1.55))),
      actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('关闭'))],
    ));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 0, 12, MediaQuery.of(context).viewInsets.bottom + 12),
        child: LiquidGlassBox(
          borderRadius: BorderRadius.circular(26),
          blur: 28,
          tint: const Color(0xC8121626),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _ctrl,
                        autofocus: true,
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                        onSubmitted: (_) {
                          _searched = true;
                          _search();
                        },
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search_rounded, color: Colors.white54, size: 20),
                          suffixIcon: _ctrl.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 18),
                                  onPressed: () {
                                    _ctrl.clear();
                                    setState(() {
                                      _embyHits = const [];
                                      _bgmHits = const [];
                                      _embyErr = null;
                                      _bgmErr = null;
                                      _searched = false;
                                    });
                                  },
                                )
                              : null,
                          hintText: '搜索番剧、Emby 片库，或粘贴 .m3u8 直链',
                          hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.08),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(999),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          isDense: true,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF3B82F6),
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                      ),
                      onPressed: _busy
                          ? null
                          : () {
                              _searched = true;
                              _search();
                            },
                      child: _busy
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('搜索'),
                    ),
                  ],
                ),
                if (!_searched && _history.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        const Text('最近搜索', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                        const Spacer(),
                        TextButton(onPressed: () async {
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.remove('anime_search_history');
                          if (mounted) setState(() => _history = const []);
                        }, child: const Text('清除')),
                      ]),
                      ConstrainedBox(constraints: const BoxConstraints(maxHeight: 110), child: SingleChildScrollView(
                        child: Wrap(spacing: 6, runSpacing: 4, children: [
                        for (final query in _history) ActionChip(label: Text(query), onPressed: () {
                          _ctrl.text = query;
                          setState(() => _searched = true);
                          _search();
                        }),
                      ]))),
                    ]),
                  ),
                if (_searched && (_embyHits.isNotEmpty || _bgmHits.isNotEmpty))
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(children: [
                      Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
                        for (var i = 0; i < 3; i++) Padding(padding: const EdgeInsets.only(right: 5),
                          child: ChoiceChip(label: Text(['全部', 'Emby', 'Bangumi'][i]), selected: _sourceFilter == i,
                            onSelected: (_) => setState(() => _sourceFilter = i))),
                      ]))),
                      IconButton(tooltip: _gridResults ? '列表显示' : '海报显示',
                        icon: Icon(_gridResults ? Icons.view_list_rounded : Icons.grid_view_rounded, color: Colors.white70),
                        onPressed: () => setState(() => _gridResults = !_gridResults)),
                    ]),
                  ),
                if (_embyErr != null || _bgmErr != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_embyErr != null)
                          Text('Emby 搜索异常：$_embyErr', style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 11.5)),
                        if (_bgmErr != null)
                          Text('Bangumi 搜索异常：$_bgmErr', style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 11.5)),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                if (_embyHits.isEmpty && _bgmHits.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 22),
                    child: Text(
                      _busy
                          ? '正在检索 Emby 与 Bangumi…'
                          : (_searched ? '未找到匹配内容，换个关键词试试' : '支持关键词检索或直接粘贴 .m3u8 / .mp4 直链播放'),
                      style: const TextStyle(color: Colors.white54, fontSize: 12.5),
                    ),
                  )
                else if ((_sourceFilter == 1 && _embyHits.isEmpty) || (_sourceFilter == 2 && _bgmHits.isEmpty))
                  const Padding(padding: EdgeInsets.all(16), child: Text('此来源暂无匹配结果', style: TextStyle(color: Colors.white54)))
                else if (_gridResults)
                  Flexible(child: GridView.count(
                    shrinkWrap: true, crossAxisCount: MediaQuery.sizeOf(context).width > 600 ? 5 : 3,
                    mainAxisSpacing: 12, crossAxisSpacing: 10, childAspectRatio: 0.61,
                    children: [
                      if (_sourceFilter != 2)
                        for (final item in _embyHits) _SearchPoster(
                          title: item.displayTitle, source: 'Emby', image: EmbyService.imageUrl(s.embyServerUrl, item.id),
                          onTap: () => widget.onSelectEmby(item)),
                      if (_sourceFilter != 1)
                        for (final item in _bgmHits) _SearchPoster(
                          title: item.displayName, source: 'Bangumi', image: item.imageUrl,
                          onTap: () => _showBangumi(item)),
                    ],
                  ))
                else
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        if (_sourceFilter != 2 && _embyHits.isNotEmpty)
                          const Padding(
                            padding: EdgeInsets.only(left: 4, bottom: 6),
                            child: Text('Emby 服务器在线可播', style: TextStyle(color: Color(0xFF4ADE80), fontSize: 11.5, fontWeight: FontWeight.w700)),
                          ),
                        for (final item in _sourceFilter == 2 ? const <EmbyMediaItem>[] : _embyHits)
                          ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: SizedBox(
                                width: 42,
                                height: 58,
                                child: Image.network(
                                  EmbyService.imageUrl(s.embyServerUrl, item.id),
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const ColoredBox(
                                    color: Color(0xFF1F2640),
                                    child: Icon(Icons.play_arrow_rounded, color: Color(0xFF4ADE80)),
                                  ),
                                ),
                              ),
                            ),
                            title: Text(item.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                            subtitle: Text(
                              item.productionYear > 0 ? '${item.productionYear} · Emby 在线可播' : 'Emby 在线可播',
                              style: const TextStyle(color: Colors.white54, fontSize: 11.5),
                            ),
                            trailing: const Icon(Icons.play_circle_fill_rounded, color: Color(0xFF4ADE80)),
                            onTap: () => widget.onSelectEmby(item),
                          ),
                        if (_sourceFilter != 1 && _bgmHits.isNotEmpty)
                          const Padding(
                            padding: EdgeInsets.only(left: 4, top: 10, bottom: 6),
                            child: Text('Bangumi 条目资料', style: TextStyle(color: Color(0xFFA394FF), fontSize: 11.5, fontWeight: FontWeight.w700)),
                          ),
                        for (final a in _sourceFilter == 1 ? const <BangumiAnime>[] : _bgmHits)
                          ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: SizedBox(
                                width: 42,
                                height: 58,
                                child: a.imageUrl.isNotEmpty
                                    ? Image.network(a.imageUrl, fit: BoxFit.cover)
                                    : const ColoredBox(
                                        color: Color(0xFF1F2640),
                                        child: Icon(Icons.tv_rounded, color: Color(0xFFA394FF)),
                                      ),
                              ),
                            ),
                            title: Text(a.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                            subtitle: Text(
                              'Bangumi${a.airDate.isNotEmpty ? ' · ${a.airDate}' : ''}${a.score > 0 ? ' · ${a.score.toStringAsFixed(1)}分' : ''}',
                              style: const TextStyle(color: Colors.white54, fontSize: 11.5),
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white38),
                            onTap: () => showDialog<void>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                backgroundColor: const Color(0xFF141826),
                                title: Text(a.displayName, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
                                content: SingleChildScrollView(
                                  child: Text(
                                    a.summary.trim().isNotEmpty ? a.summary.trim() : 'Bangumi 暂未收录该条目简介。',
                                    style: const TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.55),
                                  ),
                                ),
                                actions: [
                                  TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('关闭')),
                                ],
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
      ),
    );
  }
}

class _SearchPoster extends StatelessWidget {
  final String title, source, image;
  final VoidCallback onTap;
  const _SearchPoster({required this.title, required this.source, required this.image, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true, label: '$title · $source',
    child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(14), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(12), child: SizedBox.expand(
          child: Stack(fit: StackFit.expand, children: [
            if (image.isNotEmpty) Image.network(image, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF252A40)))
            else const ColoredBox(color: Color(0xFF252A40)),
            Align(alignment: Alignment.bottomLeft, child: Container(
              margin: const EdgeInsets.all(5), padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(8)),
              child: Text(source, style: const TextStyle(color: Colors.white, fontSize: 10)))),
          ]),
        ))),
        const SizedBox(height: 5),
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12)),
      ],
    )),
  );
}

class _HeroSlide {
  final String title;
  final String? altTitle;
  final String overview;
  final String imageUrl;
  final String? fallbackLogoUrl;
  final List<String> genres;
  final bool preferMovie;
  final EmbyMediaItem? embyItem;
  final BangumiAnime? bangumiItem;

  const _HeroSlide({
    required this.title,
    this.altTitle,
    required this.overview,
    required this.imageUrl,
    this.fallbackLogoUrl,
    this.genres = const [],
    this.preferMovie = false,
    this.embyItem,
    this.bangumiItem,
  });
}

/* ---------------- 图 1：首页 Emby 分类横向海报书架 ---------------- */
