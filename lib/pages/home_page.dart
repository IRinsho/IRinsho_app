import 'package:flutter/material.dart';

import '../data/archive_models.dart';
import '../theme/ir_theme.dart';
import 'notes_page.dart';

class HomePage extends StatelessWidget {
  final ArchiveData data;
  final bool syncing;
  final VoidCallback onSync;
  final ValueChanged<int> onJumpTab;

  const HomePage({
    super.key,
    required this.data,
    required this.syncing,
    required this.onSync,
    required this.onJumpTab,
  });

  @override
  Widget build(BuildContext context) {
    final latest = data.notes.isNotEmpty ? data.notes.first : null;
    final moreNotes = data.notes.length > 1 ? data.notes.skip(1).take(3).toList() : const <NoteItem>[];

    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.78),
          radius: 1.15,
          colors: [Color(0x454A3BC8), Color(0xFF06060C), IrColors.bg],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 108),
          children: [
            Row(
              children: [
                const Text(
                  'PERSONAL ARCHIVE',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 2,
                    color: IrColors.accentLight,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: syncing ? null : onSync,
                  icon: syncing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: IrColors.accentLight),
                        )
                      : const Icon(Icons.sync_rounded, size: 17, color: IrColors.accentLight),
                  label: Text(
                    syncing ? '同步中' : '同步',
                    style: const TextStyle(color: IrColors.ink, fontSize: 13),
                  ),
                  style: TextButton.styleFrom(
                    backgroundColor: const Color(0x1FFFFFFF),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    shape: const StadiumBorder(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            RichText(
              text: TextSpan(
                style: const TextStyle(
                  fontSize: 48,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1.8,
                  height: 1,
                  color: IrColors.ink,
                ),
                children: [
                  TextSpan(text: data.site.homeTitle),
                  const TextSpan(text: '.', style: TextStyle(color: IrColors.accentLight)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              data.site.homeMotto,
              style: const TextStyle(fontSize: 15, height: 1.6, color: IrColors.ink2),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                _StatPill(label: '笔记', value: '${data.notes.length}', onTap: () => onJumpTab(1)),
                const SizedBox(width: 10),
                _StatPill(label: '照片', value: '${data.photos.length}', onTap: () => onJumpTab(2)),
                const SizedBox(width: 10),
                _StatPill(label: '影像', value: '${data.videos.length}', onTap: () => onJumpTab(2)),
              ],
            ),
            if (latest != null) ...[
              const SizedBox(height: 36),
              Row(
                children: [
                  const Text(
                    '最近写下的',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: IrColors.ink),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => onJumpTab(1),
                    child: const Text('全部 ↗', style: TextStyle(color: IrColors.ink2, fontSize: 13)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _FeaturedNoteCard(
                note: latest,
                coverUrl: data.site.resolveUrl(latest.cover),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => NoteDetailPage(note: latest)),
                ),
              ),
            ],
            if (moreNotes.isNotEmpty) ...[
              const SizedBox(height: 14),
              ...moreNotes.map(
                (note) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => NoteDetailPage(note: note)),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: IrColors.line),
                    ),
                    tileColor: IrColors.panel,
                    title: Text(
                      note.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: IrColors.ink, fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${note.category}  ·  ${note.date}',
                      style: const TextStyle(color: IrColors.ink3, fontSize: 12),
                    ),
                    trailing: const Icon(Icons.north_east_rounded, size: 16, color: IrColors.ink3),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const _StatPill({required this.label, required this.value, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: IrColors.panel,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: IrColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: IrColors.ink),
              ),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(fontSize: 12, color: IrColors.ink3)),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeaturedNoteCard extends StatelessWidget {
  final NoteItem note;
  final String coverUrl;
  final VoidCallback onTap;

  const _FeaturedNoteCard({
    required this.note,
    required this.coverUrl,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1F1B3E), IrColors.panel],
          ),
          border: Border.all(color: IrColors.accentLight.withValues(alpha: 0.3)),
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
                    style: const TextStyle(fontSize: 12, color: IrColors.accentLight),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    note.title,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: IrColors.ink),
                  ),
                  if (note.summary.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      note.summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, height: 1.55, color: IrColors.ink2),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
