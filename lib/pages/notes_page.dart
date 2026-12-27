import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../data/archive_models.dart';
import '../theme/ir_theme.dart';

class NotesPage extends StatefulWidget {
  final ArchiveData data;

  const NotesPage({super.key, required this.data});

  @override
  State<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends State<NotesPage> {
  String _query = '';
  String _category = '全部';

  @override
  Widget build(BuildContext context) {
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
                const Text(
                  'NOTEBOOK / 02',
                  style: TextStyle(fontSize: 11, letterSpacing: 2, color: IrColors.accentLight),
                ),
                const SizedBox(height: 6),
                Text(
                  '笔记残片 (${filtered.length})',
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: IrColors.ink),
                ),
                const SizedBox(height: 14),
                TextField(
                  onChanged: (v) => setState(() => _query = v),
                  style: const TextStyle(color: IrColors.ink),
                  decoration: const InputDecoration(
                    hintText: '搜索标题、摘要或标签…',
                    prefixIcon: Icon(Icons.search_rounded, color: IrColors.ink3),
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
                  selectedColor: const Color(0x406B5BFF),
                  backgroundColor: IrColors.panel,
                  labelStyle: TextStyle(
                    color: active ? IrColors.ink : IrColors.ink2,
                    fontSize: 12.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  ),
                  side: BorderSide(color: active ? IrColors.accentLight : IrColors.line),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: filtered.isEmpty
                ? const Center(
                    child: Text('没有匹配的笔记', style: TextStyle(color: IrColors.ink3)),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 108),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final note = filtered[i];
                      return InkWell(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => NoteDetailPage(note: note)),
                        ),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: IrColors.panel,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: note.pinned ? IrColors.accentLight.withValues(alpha: 0.45) : IrColors.line,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    '${note.category}  ·  ${note.date}',
                                    style: const TextStyle(fontSize: 11.5, color: IrColors.accentLight),
                                  ),
                                  if (note.pinned) ...[
                                    const SizedBox(width: 8),
                                    const Text('置顶', style: TextStyle(fontSize: 11, color: IrColors.ink2)),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                note.title,
                                style: const TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w600,
                                  color: IrColors.ink,
                                ),
                              ),
                              if (note.summary.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  note.summary,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13, height: 1.5, color: IrColors.ink2),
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

  const NoteDetailPage({super.key, required this.note});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(note.category, style: const TextStyle(fontSize: 14, color: IrColors.ink2))),
      body: Markdown(
        data: '# ${note.title}\n\n${note.content}',
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
        styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
          h1: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: IrColors.ink, height: 1.3),
          h2: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: IrColors.ink, height: 1.4),
          p: const TextStyle(fontSize: 15, height: 1.75, color: Color(0xFFE4E5EE)),
          code: const TextStyle(color: IrColors.accentLight, backgroundColor: IrColors.panel),
          codeblockDecoration: BoxDecoration(
            color: IrColors.panel,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: IrColors.line),
          ),
        ),
      ),
    );
  }
}
