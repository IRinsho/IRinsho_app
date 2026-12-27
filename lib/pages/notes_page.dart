import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../data/archive_models.dart';
import '../state/app_settings.dart';
import '../theme/ir_theme.dart';
import '../widgets/bounce_tap.dart';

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

class NoteDetailPage extends StatelessWidget {
  final NoteItem note;
  final AppSettings settings;

  const NoteDetailPage({super.key, required this.note, required this.settings});

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final scale = settings.noteFontScale;
        return Scaffold(
          appBar: AppBar(
            title: Text(note.category, style: TextStyle(fontSize: 14, color: p.ink2)),
          ),
          body: Markdown(
            data: '# ${note.title}\n\n${note.content}',
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
            styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
              h1: TextStyle(fontSize: 26 * scale, fontWeight: FontWeight.w700, color: p.ink, height: 1.3),
              h2: TextStyle(fontSize: 20 * scale, fontWeight: FontWeight.w700, color: p.ink, height: 1.4),
              p: TextStyle(
                fontSize: 15 * scale,
                height: 1.75,
                color: p.isDark ? const Color(0xFFE4E5EE) : const Color(0xFF232534),
              ),
              code: TextStyle(color: p.accentLight, backgroundColor: p.panelElevated),
              codeblockDecoration: BoxDecoration(
                color: p.panel,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.line),
              ),
            ),
          ),
        );
      },
    );
  }
}
