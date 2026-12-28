import 'package:flutter/material.dart';

import '../data/archive_models.dart';
import '../state/app_settings.dart';
import '../theme/ir_theme.dart';
import '../widgets/bounce_tap.dart';
import 'notes_page.dart';
import 'archive_videos_page.dart';

class HomePage extends StatelessWidget {
  final ArchiveData data;
  final AppSettings settings;
  final bool syncing;
  final Future<void> Function() onSync;
  final ValueChanged<int> onJumpTab;

  const HomePage({
    super.key,
    required this.data,
    required this.settings,
    required this.syncing,
    required this.onSync,
    required this.onJumpTab,
  });

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    final recent = data.notes.where((n) => n.id == settings.recentNoteId);
    final latest = recent.isNotEmpty ? recent.first : (data.notes.isNotEmpty ? data.notes.first : null);
    final moreNotes = data.notes.where((n) => n != latest).take(3).toList();
    final previewPhotos = data.photos.take(2).toList();

    return Container(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(-0.2, -0.82),
          radius: 1.05,
          colors: [p.heroGlow, p.bg],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 114),
          children: [
            Row(
              children: [
                Text(
                  'PERSONAL ARCHIVE',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 2.2,
                    color: p.accentLight,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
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
                  fontSize: 48,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -2,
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
                                child: Image.network(
                                  data.site.resolveUrl(photo.src),
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    color: p.panel,
                                    child: Icon(Icons.photo_outlined, color: p.ink3),
                                  ),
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
