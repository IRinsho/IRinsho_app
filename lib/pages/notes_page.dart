import 'package:flutter/material.dart';

import '../data/archive_models.dart';
import '../state/app_settings.dart';
import '../theme/ir_theme.dart';
import '../widgets/bounce_tap.dart';
import '../widgets/modern_markdown.dart';

class NotesPage extends StatefulWidget {
  final ArchiveData data;
  final AppSettings settings;

  const NotesPage({super.key, required this.data, required this.settings});

  @override
  State<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends State<NotesPage> {
  String _query = '';
  String _category = '全部';

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    final q = _query.trim().toLowerCase();
    final filtered = widget.data.notes.where((n) {
      if (_category != '全部' && n.category != _category) return false;
      if (q.isEmpty) return true;
      return n.title.toLowerCase().contains(q) ||
          n.summary.toLowerCase().contains(q) ||
          n.tags.any((t) => t.toLowerCase().contains(q));
    }).toList();

    final categories = widget.data.categories;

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
                Text(
                  'NOTEBOOK / 02',
                  style: TextStyle(fontSize: 11, letterSpacing: 2, color: p.accentLight, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Text(
                  '笔记残片 (${filtered.length})',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: p.ink),
                ),
                const SizedBox(height: 14),
                TextField(
                  onChanged: (v) => setState(() => _query = v),
                  style: TextStyle(color: p.ink),
                  decoration: InputDecoration(
                    hintText: '搜索标题、摘要或标签…',
                    prefixIcon: Icon(Icons.search_rounded, color: p.ink3),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final c = categories[i];
                final active = c == _category;
                return ChoiceChip(
                  label: Text(c),
                  selected: active,
                  onSelected: (_) => setState(() => _category = c),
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
            child: filtered.isEmpty
                ? Center(
                    child: Text('没有匹配的笔记', style: TextStyle(color: p.ink3)),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 114),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final note = filtered[i];
                      return BounceTap(
                        enabled: widget.settings.springMotion,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => NoteDetailPage(note: note, settings: widget.settings),
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: p.panel,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: note.pinned ? p.accentLight.withValues(alpha: 0.45) : p.line,
                            ),
                            boxShadow: [
                              if (!p.isDark)
                                const BoxShadow(
                                  color: Color(0x0A141428),
                                  blurRadius: 14,
                                  offset: Offset(0, 6),
                                ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    '${note.category}  ·  ${note.date}',
                                    style: TextStyle(fontSize: 11.5, color: p.accentLight, fontWeight: FontWeight.w500),
                                  ),
                                  if (note.pinned) ...[
                                    const SizedBox(width: 8),
                                    Text('置顶', style: TextStyle(fontSize: 11, color: p.ink2)),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                note.title,
                                style: TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w600,
                                  color: p.ink,
                                ),
                              ),
                              if (note.summary.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  note.summary,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 13, height: 1.5, color: p.ink2),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class NoteDetailPage extends StatefulWidget {
  final NoteItem note;
  final AppSettings settings;

  const NoteDetailPage({super.key, required this.note, required this.settings});

  @override
  State<NoteDetailPage> createState() => _NoteDetailPageState();
}

class _NoteDetailPageState extends State<NoteDetailPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.settings.recordRecentNote(widget.note.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final note = widget.note;
    final settings = widget.settings;
    final p = IrPalette.of(context);
    final readingMinutes = (note.content.length / 450).ceil().clamp(1, 99);

    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final scale = settings.noteFontScale;
        return Scaffold(
          appBar: AppBar(
            title: Text(
              note.category,
              style: TextStyle(fontSize: 13.5, color: p.ink2, fontWeight: FontWeight.w600),
            ),
          ),
          body: ModernMarkdownView(
            content: note.content,
            fontScale: scale,
            header: Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: p.accent.withValues(alpha: p.isDark ? 0.28 : 0.14),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: p.accentLight.withValues(alpha: 0.4)),
                        ),
                        child: Text(
                          note.category,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: p.isDark ? Colors.white : p.accent,
                          ),
                        ),
                      ),
                      if (note.date.isNotEmpty)
                        Text(note.date, style: TextStyle(fontSize: 12, color: p.ink3)),
                      Text('·  约 $readingMinutes 分钟', style: TextStyle(fontSize: 12, color: p.ink3)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    note.title,
                    style: TextStyle(
                      fontSize: 27 * scale,
                      fontWeight: FontWeight.w800,
                      height: 1.28,
                      letterSpacing: -0.5,
                      color: p.ink,
                    ),
                  ),
                  if (note.tags.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: note.tags
                          .map(
                            (tag) => Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: p.panel,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: p.line),
                              ),
                              child: Text(
                                '#$tag',
                                style: TextStyle(fontSize: 11.5, color: p.ink2),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Divider(height: 1, color: p.line),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
