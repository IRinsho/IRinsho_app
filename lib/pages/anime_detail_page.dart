import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/emby_service.dart';
import '../data/episode_seasons.dart';
import '../data/watch_plan.dart';
import '../state/app_settings.dart';
import '../theme/ir_theme.dart';
import '../widgets/bounce_tap.dart';
import '../widgets/artwork_accent.dart';
import '../widgets/media_logo_title.dart';
import 'player_page.dart';
import 'subject_relations_page.dart';

class AnimeDetailPage extends StatefulWidget {
  final AppSettings settings;
  final EmbyMediaItem initialItem;
  final Object? heroTag;

  const AnimeDetailPage({
    super.key,
    required this.settings,
    required this.initialItem,
    this.heroTag,
  });

  @override
  State<AnimeDetailPage> createState() => _AnimeDetailPageState();
}

class _AnimeDetailPageState extends State<AnimeDetailPage> {
  late EmbyMediaItem _item;
  List<EmbyMediaItem> _episodes = const [];
  Map<int, List<EmbyMediaItem>> _seasons = const {};
  int? _selectedSeason;
  bool _loading = true;
  bool _isFavorite = false;
  bool _expandOverview = false;
  bool _episodeList = false;
  int _artTab = 0; // 0=海报, 1=剧照, 2=Logo

  @override
  void initState() {
    super.initState();
    _item = widget.initialItem;
    _isFavorite = widget.initialItem.isFavorite;
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    final s = widget.settings;
    if (!s.hasEmbyConfig) {
      setState(() => _loading = false);
      return;
    }
    try {
      final detailFuture = EmbyService.fetchItemDetail(
        serverUrl: s.embyServerUrl,
        apiKey: s.embyApiKey,
        userId: s.embyUserId,
        itemId: _item.id,
      );
      final epsFuture = _item.isSeries
          ? EmbyService.fetchEpisodes(
              serverUrl: s.embyServerUrl,
              apiKey: s.embyApiKey,
              userId: s.embyUserId,
              seriesId: _item.id,
            )
          : Future.value(const <EmbyMediaItem>[]);
      final results = await Future.wait([detailFuture, epsFuture]);
      if (!mounted) return;
      final detail = results[0] as EmbyMediaItem?;
      final eps = results[1] as List<EmbyMediaItem>;
      final seasons = groupEpisodesBySeason(eps);
      final ordered = seasons.values.expand((e) => e).toList();
      setState(() {
        if (detail != null) {
          _item = detail;
          _isFavorite = detail.isFavorite;
        }
        _episodes = ordered;
        _seasons = seasons;
        if (!seasons.containsKey(_selectedSeason)) {
          _selectedSeason = preferredEpisode(ordered)?.parentIndexNumber;
        }
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleFavorite() async {
    final next = !_isFavorite;
    if (widget.settings.springMotion) HapticFeedback.lightImpact();
    setState(() => _isFavorite = next);
    try {
      await EmbyService.setFavorite(
        serverUrl: widget.settings.embyServerUrl,
        apiKey: widget.settings.embyApiKey,
        userId: widget.settings.embyUserId,
        itemId: _item.id,
        favorite: next,
      );
    } catch (_) {
      if (mounted) setState(() => _isFavorite = !next);
    }
  }

  void _playEpisode(EmbyMediaItem target, {List<EmbyMediaItem>? queue}) {
    final s = widget.settings;
    final url = EmbyService.streamUrl(
      serverUrl: s.embyServerUrl,
      apiKey: s.embyApiKey,
      itemId: target.id,
    );
    final epCode = target.episodeCode;
    final displayTitle = epCode.isNotEmpty ? '$epCode · ${target.name}' : target.name;
    final backdrop = _item.hasBackdrop
        ? EmbyService.backdropImageUrl(s.embyServerUrl, _item.id)
        : EmbyService.imageUrl(s.embyServerUrl, _item.id);
    final fallbackLogo = EmbyService.resolveLogoUrl(s.embyServerUrl, _item);
    final activeSource = target.primarySource ?? _item.primarySource;
    final subStreams = (activeSource?.streams ?? const [])
        .where((st) => st.type == 'Subtitle')
        .toList();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayerPage(
          itemId: target.id,
          title: displayTitle,
          seriesName: _item.displayTitle,
          genres: _item.genres,
          episodeNumber: target.indexNumber > 0 ? target.indexNumber : null,
          initialPositionTicks: target.playbackPositionTicks,
          preferMovie: !_item.isSeries,
          streamUrl: url,
          backdropUrl: backdrop,
          fallbackLogoUrl: fallbackLogo,
          specBadges: activeSource?.specBadges ?? const [],
          mediaSourceId: activeSource?.id ?? '',
          embySubtitleStreams: subStreams,
          serverLabel: 'Emby',
          episodesQueue: queue ?? _episodes,
          settings: s,
        ),
      ),
    ).then((_) {
      if (mounted) _loadDetails();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    final s = widget.settings;
    final backdrop = _item.hasBackdrop
        ? EmbyService.backdropImageUrl(s.embyServerUrl, _item.id)
        : EmbyService.imageUrl(s.embyServerUrl, _item.id);
    final poster = EmbyService.imageUrl(s.embyServerUrl, _item.id);
    final fallbackLogo = EmbyService.resolveLogoUrl(s.embyServerUrl, _item);
    final primaryEp = preferredEpisode(_episodes) ?? _item;
    final seasonEpisodes = _seasons[_selectedSeason] ?? const <EmbyMediaItem>[];
    final source = primaryEp.primarySource ?? _item.primarySource;
    final badges = source?.specBadges ?? const <String>[];
    final overviewText = _item.overview.trim();

    return ArtworkAccent(url: backdrop, onDarkSurface: true, builder: (context, accent) => Scaffold(
      backgroundColor: const Color(0xFF0E1428),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF131B36), Color(0xFF0E1428), Color(0xFF090C18)],
          ),
        ),
        child: CustomScrollView(
          slivers: [
            // 图 7 顶部全屏海报 + 居中大 Logo + 状态胶囊
            SliverToBoxAdapter(
              child: SizedBox(
                height: (MediaQuery.sizeOf(context).height * 0.48).clamp(260.0, 430.0),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.network(
                      backdrop,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Image.network(
                        poster,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(color: const Color(0xFF14182E)),
                      ),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [0.0, 0.42, 0.80, 1.0],
                          colors: [
                            Color(0x72000000),
                            Colors.transparent,
                            Color(0xCC0E1428),
                            Color(0xFF0E1428),
                          ],
                        ),
                      ),
                    ),
                    SafeArea(
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          child: Row(
                            children: [
                              _GlassCircleBtn(
                                icon: Icons.arrow_back_ios_new_rounded,
                                onTap: () => Navigator.of(context).pop(),
                              ),
                              const Spacer(),
                              _GlassCircleBtn(
                                icon: Icons.refresh_rounded,
                                onTap: () {
                                  setState(() => _loading = true);
                                  _loadDetails();
                                },
                              ),
                              const SizedBox(width: 8),
                              _GlassCircleBtn(
                                icon: _isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                iconColor: _isFavorite ? const Color(0xFFFF5C8A) : Colors.white,
                                onTap: _toggleFavorite,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 20,
                      right: 20,
                      bottom: 12,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox(
                              width: 88,
                              height: 132,
                              child: widget.heroTag == null ? Image.network(poster, fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF252638)))
                                : Hero(tag: widget.heroTag!, child: Image.network(poster, fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF252638)))),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('LUMIARK  /  MEDIA',
                                  style: TextStyle(color: accent, fontSize: 10,
                                    fontWeight: FontWeight.w700, letterSpacing: 1.8)),
                                const SizedBox(height: 6),
                                MediaLogoTitle(
                                  tmdbApiKey: s.tmdbApiKey,
                                  title: _item.displayTitle,
                                  fallbackLogoUrl: fallbackLogo,
                                  preferMovie: !_item.isSeries,
                                  maxHeight: 64,
                                  maxWidth: 220,
                                  alignment: Alignment.centerLeft,
                                  fallbackStyle: const TextStyle(color: Colors.white,
                                    fontSize: 24, fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    if (_item.productionYear > 0) _MetaPill(text: '${_item.productionYear}'),
                                    ..._item.genres.take(2).map((g) => _MetaPill(text: g)),
                                    if (_item.status.isNotEmpty)
                                      _MetaPill(text: _item.status == 'Ended' ? '已完结' : '连载中'),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverLayoutBuilder(builder: (context, constraints) => SliverAppBar(
              pinned: true, backgroundColor: const Color(0xFF11182D), foregroundColor: Colors.white,
              title: Opacity(opacity: MediaQuery.disableAnimationsOf(context) ? 1 :
                (constraints.scrollOffset / 42).clamp(0.0, 1.0),
                child: Text(_item.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis)),
              actions: [IconButton(tooltip: _isFavorite ? '取消收藏' : '收藏', onPressed: _toggleFavorite,
                icon: AnimatedSwitcher(duration: widget.settings.springMotion && !MediaQuery.disableAnimationsOf(context)
                  ? const Duration(milliseconds: 260) : Duration.zero,
                  child: Icon(_isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                    key: ValueKey(_isFavorite), color: _isFavorite ? const Color(0xFFFF6599) : Colors.white,
                    shadows: _isFavorite && widget.settings.springMotion && !MediaQuery.disableAnimationsOf(context)
                      ? const [Shadow(color: Color(0xFFFF6599), blurRadius: 14)] : const [])))],
            )),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                ((MediaQuery.sizeOf(context).width - 900) / 2).clamp(18.0, double.infinity),
                6,
                ((MediaQuery.sizeOf(context).width - 900) / 2).clamp(18.0, double.infinity),
                48,
              ),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  // 播放主按钮 + 右侧收藏 / 刷新按钮组
                  Row(
                    children: [
                      Expanded(
                        child: BounceTap(
                          enabled: s.springMotion,
                          onTap: _item.isSeries && _episodes.isEmpty
                              ? null
                              : () => _playEpisode(primaryEp, queue: _episodes),
                          child: Container(
                            height: 50,
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.90),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.play_arrow_rounded, color: Colors.black, size: 26),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        primaryEp.playbackPositionTicks > 0 ? '继续播放' : '立即播放',
                                        style: const TextStyle(color: Colors.black, fontSize: 14.5, fontWeight: FontWeight.w800),
                                      ),
                                      if (_episodes.isNotEmpty)
                                        Text(
                                          '${primaryEp.episodeCode} · ${primaryEp.name}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(color: Colors.black54, fontSize: 10.5, fontWeight: FontWeight.w600),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      _GlassCircleBtn(
                        size: 48,
                        icon: _isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        iconColor: _isFavorite ? const Color(0xFFFF5C8A) : Colors.white,
                        onTap: _toggleFavorite,
                      ),
                    ],
                  ),
                  // 简介区（支持点击展开完整内容）
                  const SizedBox(height: 16),
                  GestureDetector(
                    onTap: () {
                      if (overviewText.isNotEmpty) {
                        setState(() => _expandOverview = !_expandOverview);
                      }
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          overviewText.isNotEmpty ? overviewText : '暂无剧情简介（等待服务器刮削信息）。',
                          maxLines: _expandOverview ? 20 : 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.58),
                        ),
                        if (overviewText.length > 70)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              _expandOverview ? '收起简介' : '展开全部简介',
                              style: const TextStyle(color: Color(0xFF8AB4FF), fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (_item.communityRating > 0) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF5C518),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            '评分',
                            style: TextStyle(color: Colors.black, fontSize: 10, fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _item.communityRating.toStringAsFixed(1),
                          style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ],
                  Wrap(spacing: 8, children: [
                    TextButton.icon(onPressed: () async {
                      final added = await WatchPlan.toggle(_item);
                      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(added ? '已加入观看计划' : '已移出观看计划')));
                    }, icon: const Icon(Icons.playlist_add_rounded), label: const Text('切换观看计划')),
                    TextButton.icon(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => SubjectRelationsPage(title: _item.displayTitle))),
                      icon: const Icon(Icons.account_tree_outlined), label: const Text('作品关系')),
                  ]),
                  // 分集横滑卡片
                  if (_loading) ...[
                    const SizedBox(height: 28),
                    Center(child: CircularProgressIndicator(color: p.accentLight)),
                  ] else if (_episodes.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        const Text(
                          '剧集',
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                        const Spacer(),
                        Text('${seasonEpisodes.length} 集', style: const TextStyle(color: Colors.white60, fontSize: 13)),
                        IconButton(tooltip: _episodeList ? '卡片布局' : '列表布局',
                          onPressed: () => setState(() => _episodeList = !_episodeList),
                          icon: Icon(_episodeList ? Icons.grid_view_rounded : Icons.view_list_rounded, color: Colors.white70)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (_seasons.length > 3)
                      DropdownButton<int>(
                        value: _selectedSeason,
                        dropdownColor: const Color(0xFF1B2036),
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                        items: [for (final season in _seasons.keys)
                          DropdownMenuItem(value: season, child: Text(seasonLabel(season)))],
                        onChanged: (season) => setState(() => _selectedSeason = season),
                      )
                    else SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final season in _seasons.keys)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(seasonLabel(season)),
                                selected: _selectedSeason == season,
                                onSelected: (_) => setState(() => _selectedSeason = season),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_episodeList) ...[
                      for (final ep in seasonEpisodes) ListTile(contentPadding: EdgeInsets.zero,
                        leading: Icon(ep.played ? Icons.check_circle_outline : Icons.play_circle_outline, color: Colors.white70),
                        title: Text(ep.episodeCode + ' · ' + ep.name, style: const TextStyle(color: Colors.white)),
                        subtitle: ep.overview.isEmpty ? null : Text(ep.overview, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white60)),
                        onTap: () => _playEpisode(ep, queue: _episodes)),
                    ] else SizedBox(
                      height: MediaQuery.sizeOf(context).width >= 700 ? 370 : 186,
                      child: GridView.builder(
                        scrollDirection: Axis.horizontal,
                        key: ValueKey(_selectedSeason),
                        itemCount: seasonEpisodes.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: MediaQuery.sizeOf(context).width >= 700 ? 2 : 1,
                          mainAxisSpacing: 12, crossAxisSpacing: 8,
                          childAspectRatio: 186 / 204,
                        ),
                        itemBuilder: (_, i) {
                          final ep = seasonEpisodes[i];
                          final epImg = ep.hasPrimaryImage
                              ? EmbyService.imageUrl(s.embyServerUrl, ep.id)
                              : backdrop;
                          return GestureDetector(
                            onTap: () => _playEpisode(ep, queue: _episodes),
                            child: SizedBox(
                              width: 204,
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
                                          Image.network(
                                            epImg,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) => Container(color: const Color(0xFF1A2138)),
                                          ),
                                          if (ep.played)
                                            const Positioned(top: 6, right: 6, child: Icon(
                                              Icons.check_circle_rounded, color: Color(0xFF4ADE80), size: 20,
                                            )),
                                          if (ep.progressFraction > 0)
                                            Positioned(
                                              left: 0,
                                              right: 0,
                                              bottom: 0,
                                              child: LinearProgressIndicator(
                                                value: ep.progressFraction,
                                                minHeight: 3,
                                                backgroundColor: Colors.white24,
                                                valueColor: AlwaysStoppedAnimation(accent),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '${ep.episodeCode} · ${ep.name}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: accent, fontSize: 13, fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    ep.overview.isNotEmpty ? ep.overview : '点击直接在线播放',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white60, fontSize: 11.5, height: 1.35),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                  // 资源规格卡片
                  if (badges.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text(
                      '资源',
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF15203E).withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFF3B82F6).withValues(alpha: 0.75), width: 1.2),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: badges
                                .map(
                                  (b) => Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      b,
                                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              const Icon(Icons.dns_rounded, color: Color(0xFF4ADE80), size: 15),
                              const SizedBox(width: 6),
                              Text(
                                'Emby 直连在线串流',
                                style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 12.5, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                  // 演职人员
                  if (_item.people.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text(
                      '演职人员',
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 106,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _item.people.take(12).length,
                        separatorBuilder: (_, __) => const SizedBox(width: 14),
                        itemBuilder: (_, i) {
                          final person = _item.people[i];
                          final avatar = person.primaryImageTag.isNotEmpty
                              ? EmbyService.personImageUrl(s.embyServerUrl, person.id)
                              : '';
                          return SizedBox(
                            width: 68,
                            child: Column(
                              children: [
                                CircleAvatar(
                                  radius: 29,
                                  backgroundColor: const Color(0xFF202A4A),
                                  backgroundImage: avatar.isNotEmpty ? NetworkImage(avatar) : null,
                                  child: avatar.isEmpty
                                      ? const Icon(Icons.person_rounded, color: Colors.white38)
                                      : null,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  person.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600),
                                ),
                                Text(
                                  person.role,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white54, fontSize: 10),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                  // 类型标签
                  if (_item.genres.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    const Text(
                      '类型',
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _item.genres
                          .map(
                            (g) => Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(g, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                  // 艺术图（海报 / 剧照 / Logo）
                  const SizedBox(height: 24),
                  const Text(
                    '艺术图',
                    style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (final entry in const [(0, '海报'), (1, '剧照'), (2, 'Logo')]) ...[
                        ChoiceChip(
                          label: Text(entry.$2),
                          selected: _artTab == entry.$1,
                          showCheckmark: false,
                          selectedColor: const Color(0xFF3B82F6),
                          backgroundColor: Colors.white.withValues(alpha: 0.08),
                          labelStyle: TextStyle(
                            color: _artTab == entry.$1 ? Colors.white : Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                          side: BorderSide.none,
                          onSelected: (_) => setState(() => _artTab = entry.$1),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      height: _artTab == 0 ? 186 : 128,
                      child: _artTab == 2
                          ? Container(
                              color: const Color(0xFF141B33),
                              padding: const EdgeInsets.all(16),
                              alignment: Alignment.center,
                              child: MediaLogoTitle(
                                tmdbApiKey: s.tmdbApiKey,
                                title: _item.displayTitle,
                                fallbackLogoUrl: fallbackLogo,
                                preferMovie: !_item.isSeries,
                                maxHeight: 84,
                                maxWidth: 260,
                                alignment: Alignment.center,
                                fallbackStyle: const TextStyle(color: Colors.white70, fontSize: 18, fontWeight: FontWeight.w700),
                              ),
                            )
                          : Image.network(
                              _artTab == 0 ? poster : backdrop,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(color: const Color(0xFF141B33)),
                            ),
                    ),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    ));
  }
}

class _GlassCircleBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final Color iconColor;
  final double size;

  const _GlassCircleBtn({
    required this.icon,
    required this.onTap,
    this.iconColor = Colors.white,
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.36),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
            ),
            child: AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 240),
              transitionBuilder: (child, animation) => ScaleTransition(
                scale: CurvedAnimation(parent: animation, curve: Curves.easeOutBack), child: child),
              child: Icon(icon, key: ValueKey(icon), color: iconColor, size: 19),
            ),
          ),
        ),
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  final String text;
  final Color? color;

  const _MetaPill({required this.text, this.color});

  @override
  Widget build(BuildContext context) {
    final bg = color ?? Colors.white.withValues(alpha: 0.16);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bg.withValues(alpha: color != null ? 0.24 : 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: (color ?? Colors.white).withValues(alpha: 0.28)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color ?? Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
