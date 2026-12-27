import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/archive_models.dart';
import '../theme/ir_theme.dart';
import 'notes_page.dart';

class AtlasPage extends StatelessWidget {
  final ArchiveData data;

  const AtlasPage({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final sorted = data.notes.toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ATLAS / 04',
                  style: TextStyle(fontSize: 11, letterSpacing: 2, color: IrColors.accentLight),
                ),
                SizedBox(height: 6),
                Text(
                  '时间图谱',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: IrColors.ink),
                ),
              ],
            ),
          ),
          Expanded(
            child: sorted.isEmpty
                ? const Center(child: Text('暂无记录', style: TextStyle(color: IrColors.ink3)))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 112),
                    itemCount: sorted.length,
                    itemBuilder: (_, i) {
                      final note = sorted[i];
                      final angle = (((i * 37) % 11) - 5) * 0.011;
                      final alignRight = i.isOdd;
                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned(
                            left: 11,
                            top: 0,
                            bottom: 0,
                            child: Container(
                              width: 1.5,
                              color: IrColors.accentLight.withValues(alpha: 0.35),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 22),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  margin: const EdgeInsets.only(top: 18),
                                  width: 24,
                                  height: 24,
                                  alignment: Alignment.center,
                                  child: Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: IrColors.accentLight,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: IrColors.accent.withValues(alpha: 0.8),
                                          blurRadius: 10,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Transform.translate(
                                    offset: Offset(alignRight ? 6 : 0, 0),
                                    child: Transform.rotate(
                                      angle: angle * math.pi,
                                      child: InkWell(
                                        onTap: () => Navigator.of(context).push(
                                          MaterialPageRoute(builder: (_) => NoteDetailPage(note: note)),
                                        ),
                                        borderRadius: BorderRadius.circular(16),
                                        child: Container(
                                          padding: const EdgeInsets.all(14),
                                          decoration: BoxDecoration(
                                            color: IrColors.panel,
                                            borderRadius: BorderRadius.circular(16),
                                            border: Border.all(color: IrColors.line),
                                          ),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${note.date}  ·  ${note.category}',
                                                style: const TextStyle(fontSize: 11.5, color: IrColors.accentLight),
                                              ),
                                              const SizedBox(height: 5),
                                              Text(
                                                note.title,
                                                style: const TextStyle(
                                                  fontSize: 15.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: IrColors.ink,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
