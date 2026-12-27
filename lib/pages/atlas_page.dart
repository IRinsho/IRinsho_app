import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/archive_models.dart';
import '../state/app_settings.dart';
import '../theme/ir_theme.dart';
import '../widgets/bounce_tap.dart';
import 'notes_page.dart';

class AtlasPage extends StatelessWidget {
  final ArchiveData data;
  final AppSettings settings;

  const AtlasPage({super.key, required this.data, required this.settings});

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    final sorted = data.notes.toList()..sort((a, b) => b.date.compareTo(a.date));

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
                  'ATLAS / 04',
                  style: TextStyle(fontSize: 11, letterSpacing: 2, color: p.accentLight, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Text(
                  '时间图谱',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: p.ink),
                ),
              ],
            ),
          ),
          Expanded(
            child: sorted.isEmpty
                ? Center(child: Text('暂无记录', style: TextStyle(color: p.ink3)))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 118),
                    itemCount: sorted.length,
                    itemBuilder: (_, i) {
                      final note = sorted[i];
                      final angle = settings.springMotion ? (((i * 37) % 11) - 5) * 0.011 : 0.0;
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
                              color: p.accentLight.withValues(alpha: p.isDark ? 0.35 : 0.45),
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
                                      color: p.accentLight,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: p.accent.withValues(alpha: 0.72),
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
                                      child: BounceTap(
                                        enabled: settings.springMotion,
                                        onTap: () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => NoteDetailPage(note: note, settings: settings),
                                          ),
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.all(14),
                                          decoration: BoxDecoration(
                                            color: p.panel,
                                            borderRadius: BorderRadius.circular(18),
                                            border: Border.all(color: p.line),
                                            boxShadow: [
                                              if (!p.isDark)
                                                const BoxShadow(
                                                  color: Color(0x0B141428),
                                                  blurRadius: 14,
                                                  offset: Offset(0, 6),
                                                ),
                                            ],
                                          ),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${note.date}  ·  ${note.category}',
                                                style: TextStyle(fontSize: 11.5, color: p.accentLight, fontWeight: FontWeight.w500),
                                              ),
                                              const SizedBox(height: 5),
                                              Text(
                                                note.title,
                                                style: TextStyle(
                                                  fontSize: 15.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: p.ink,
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
