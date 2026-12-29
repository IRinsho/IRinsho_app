import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/archive_models.dart';
import '../data/viewing_store.dart';
import '../state/app_settings.dart';
import '../theme/ir_theme.dart';
import '../widgets/bounce_tap.dart';
import '../widgets/lumi_ui.dart';
import 'notes_page.dart';
import 'archive_videos_page.dart';
import 'photo_viewer.dart';
import 'viewing_space_page.dart';

class HomePage extends StatelessWidget {
  final ArchiveData data;
  final AppSettings settings;
  final bool syncing;
  final Future<void> Function() onSync;
  final ValueChanged<int> onJumpTab;
  final VoidCallback? onSearch;

  const HomePage({
    super.key,
    required this.data,
    required this.settings,
    required this.syncing,
    required this.onSync,
    required this.onJumpTab,
    this.onSearch,
  });

  List<({String title, String date, String image, VoidCallback open})> _memories(BuildContext context) {
    final now = DateTime.now();
    bool anniversary(DateTime? date) => date != null && date.year < now.year && date.month == now.month && date.day == now.day;
    bool older(DateTime? date) => date != null && date.isBefore(now.subtract(const Duration(days: 30)));
    final all = <({DateTime? date, String title, String image, VoidCallback open})>[
      for (final note in data.notes) (date: DateTime.tryParse(note.date), title: note.title, image: data.site.resolveUrl(note.cover),
        open: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => NoteDetailPage(note: note, settings: settings)))),
      for (final photo in data.photos) (date: DateTime.tryParse(photo.date), title: photo.title, image: data.site.resolveUrl(photo.src),
        open: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PhotoViewer(url: data.site.resolveUrl(photo.src), title: photo.title)))),
      for (final entry in ViewingStore.instance.entries.where((e) => e.kind == 'journal'))
        (date: entry.createdAt, title: entry.title, image: '', open: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => ViewingSpacePage(archive: data, settings: settings)))),
    ];
    var selected = all.where((e) => anniversary(e.date)).toList();
    if (selected.isEmpty) {
      selected = all.where((e) => older(e.date)).toList();
      selected.shuffle(_dailyRandom(now));
    }
    return [for (final e in selected.take(3)) (title: e.title, date: viewingDay(e.date!), image: e.image, open: e.open)];
  }

  static math.Random _dailyRandom(DateTime now) => math.Random(now.year * 1000 + now.month * 31 + now.day);

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    final recent = data.notes.where((n) => n.id == settings.recentNoteId);
    final latest = recent.isNotEmpty ? recent.first : (data.notes.isNotEmpty ? data.notes.first : null);
    final moreNotes = data.notes.where((n) => n != latest).take(3).toList();
    final previewPhotos = data.photos.take(2).toList();
    final memories = _memories(context);

    return Container(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(-0.2, -0.82),
          radius: 1.05,
          colors: [p.bg, p.bg],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: LumiConstrainedBody(
          child: ListView(
            padding: EdgeInsets.fromLTRB(20, 14, 20, lumiDockBottomPadding(context)),
            children: [
            Row(
              children: [
                Text(
                  'LumiArk',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 2.2,
                    color: p.accentLight,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                if (onSearch != null) IconButton(tooltip: '全局搜索', onPressed: onSearch, icon: const Icon(Icons.search_rounded)),
                BounceTap(
                  enabled: settings.springMotion,
                  onTap: () => settings.setThemeMode(p.isDark ? ThemeMode.light : ThemeMode.dark),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: p.panel,
                      shape: BoxShape.circle,
                      border: Border.all(color: p.line),
                    ),
                    child: Icon(
                      p.isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                      size: 17,
                      color: p.ink2,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                BounceTap(
                  enabled: settings.springMotion,
                  onTap: syncing ? null : () => onSync(),
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 13),
                    decoration: BoxDecoration(
                      color: p.panel,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: p.line),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        syncing
                            ? SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(strokeWidth: 2, color: p.accentLight),
                              )
                            : Icon(Icons.sync_rounded, size: 16, color: p.accentLight),
                        const SizedBox(width: 6),
                        Text(
                          syncing ? '同步中' : '同步',
                          style: TextStyle(color: p.ink, fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 26),
            RichText(
              text: TextSpan(
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0,
                  height: 1.0,
                  color: p.ink,
                ),
                children: [
                  TextSpan(text: data.site.homeTitle),
                  TextSpan(text: '.', style: TextStyle(color: p.accent)),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              data.site.homeMotto,
              style: TextStyle(fontSize: 15, height: 1.6, color: p.ink2),
            ),
            const SizedBox(height: 22),
            // 轻量横向统计胶囊
            Row(
              children: [
                _QuickChip(label: '笔记', count: data.notes.length, p: p, spring: settings.springMotion, onTap: () => onJumpTab(1)),
                const SizedBox(width: 8),
                _QuickChip(label: '照片', count: data.photos.length, p: p, spring: settings.springMotion, onTap: () => onJumpTab(3)),
                const SizedBox(width: 8),
                _QuickChip(label: '影像', count: data.videos.length, p: p, spring: settings.springMotion, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ArchiveVideosPage(data: data)))),
              ],
            ),
            const SizedBox(height: 12),
            LumiCard(
              springMotion: settings.springMotion,
              radius: 16,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => ViewingSpacePage(archive: data, settings: settings),
              )),
              child: Row(
                children: [
                  Icon(Icons.auto_stories_rounded, color: p.accentLight, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '观影空间 · 手账与镜头书签',
                      style: TextStyle(color: p.ink, fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 18, color: p.ink3),
                ],
              ),
            ),
            if (memories.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('记忆胶囊', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: p.ink)),
              const SizedBox(height: 10),
              SizedBox(height: 112, child: ListView.separated(
                scrollDirection: Axis.horizontal, itemCount: memories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10), itemBuilder: (_, i) {
                  final memory = memories[i];
                  return BounceTap(enabled: settings.springMotion, onTap: memory.open, child: Container(
                    width: 200, padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: p.panel,
                      borderRadius: BorderRadius.circular(16), border: Border.all(color: p.line)),
                    child: Row(children: [
                      ClipRRect(borderRadius: BorderRadius.circular(10), child: SizedBox(width: 48, height: 64,
                        child: memory.image.isNotEmpty
                            ? LumiNetworkImage(url: memory.image, cacheWidth: 160, fallbackIcon: Icons.history_rounded)
                            : ColoredBox(color: p.panelElevated, child: Icon(Icons.history_rounded, color: p.accentLight)))),
                      const SizedBox(width: 10), Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(memory.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.ink, fontWeight: FontWeight.w600, fontSize: 13)),
                          Text(memory.date, style: TextStyle(color: p.ink3, fontSize: 11)),
                        ])),
                    ]),
                  ));
                },
              )),
            ],
            if (latest != null) ...[
              const SizedBox(height: 30),
              Row(
                children: [
                  Text(recent.isNotEmpty ? '继续阅读' : '最近写下的', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: p.ink)),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => onJumpTab(1),
                    child: Text('全部 ↗', style: TextStyle(color: p.ink2, fontSize: 13)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              BounceTap(
                enabled: settings.springMotion,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => NoteDetailPage(note: latest, settings: settings),
                  ),
                ),
                child: _FeaturedCard(
                  note: latest,
                  coverUrl: data.site.resolveUrl(latest.cover),
                  p: p,
                ),
              ),
            ],
            if (moreNotes.isNotEmpty) ...[
              const SizedBox(height: 12),
              ...moreNotes.map(
                (note) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: BounceTap(
                    enabled: settings.springMotion,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => NoteDetailPage(note: note, settings: settings),
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: p.panel,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: p.line),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  note.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${note.category}  ·  ${note.date}',
                                  style: TextStyle(color: p.ink3, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.north_east_rounded, size: 16, color: p.ink3),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
            if (previewPhotos.isNotEmpty) ...[
              const SizedBox(height: 22),
              Row(
                children: [
                  Text('留住的画面', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: p.ink)),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => onJumpTab(3),
                    child: Text('相册 ↗', style: TextStyle(color: p.ink2, fontSize: 13)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: previewPhotos
                    .map(
                      (photo) => Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: photo == previewPhotos.first ? 10 : 0),
                          child: BounceTap(
                            enabled: settings.springMotion,
                            onTap: () => onJumpTab(3),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: AspectRatio(
                                aspectRatio: 16 / 10,
                                child: LumiNetworkImage(
                                  url: data.site.resolveUrl(photo.src),
                                  cacheWidth: 480,
                                  fallbackIcon: Icons.photo_outlined,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
          ],
          ),
        ),
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  final String label;
  final int count;
  final IrPalette p;
  final bool spring;
  final VoidCallback onTap;

  const _QuickChip({
    required this.label,
    required this.count,
    required this.p,
    required this.spring,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: BounceTap(
        enabled: spring,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: p.panel,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.line),
          ),
          child: Row(
            children: [
              Text(
                '$count',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.ink),
              ),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(fontSize: 12, color: p.ink3)),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeaturedCard extends StatelessWidget {
  final NoteItem note;
  final String coverUrl;
  final IrPalette p;

  const _FeaturedCard({
    required this.note,
    required this.coverUrl,
    required this.p,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: p.panel,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.isDark ? p.accentLight.withValues(alpha: 0.28) : p.line),
        boxShadow: [
          if (!p.isDark)
            const BoxShadow(
              color: Color(0x0D141428),
              blurRadius: 20,
              offset: Offset(0, 8),
            ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (coverUrl.isNotEmpty)
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Image.network(
                coverUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${note.category}  ·  ${note.date}',
                  style: TextStyle(fontSize: 12, color: p.accentLight, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 6),
                Text(
                  note.title,
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: p.ink),
                ),
                if (note.summary.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    note.summary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13.5, height: 1.55, color: p.ink2),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
