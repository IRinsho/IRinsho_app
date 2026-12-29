import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/ir_theme.dart';

class GlassDock extends StatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onChanged;
  final double blurSigma;
  final bool springMotion;
  final List<(IconData, String)> items;
  const GlassDock({super.key, required this.currentIndex, required this.onChanged,
    required this.blurSigma, required this.springMotion, this.items = _items});
  static const _items = [
    (Icons.home_rounded, '首页'), (Icons.article_rounded, '笔记'),
    (Icons.live_tv_rounded, '番剧'), (Icons.photo_library_rounded, '相册'), (Icons.person_rounded, '我的'),
  ];
  @override
  State<GlassDock> createState() => _GlassDockState();
}

class _GlassDockState extends State<GlassDock> {
  int? dragIndex;
  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    final animate = widget.springMotion && !MediaQuery.disableAnimationsOf(context);
    final blur = MediaQuery.highContrastOf(context) ? 0.0 : widget.blurSigma;
    return LayoutBuilder(builder: (context, constraints) {
      final width = (constraints.maxWidth - 12) / widget.items.length;
      int indexAt(double x) => ((x - 6) / width).floor().clamp(0, widget.items.length - 1);
      final index = dragIndex ?? widget.currentIndex;
      return GestureDetector(
        onHorizontalDragStart: (e) => setState(() => dragIndex = indexAt(e.localPosition.dx)),
        onHorizontalDragUpdate: (e) {
          final next = indexAt(e.localPosition.dx);
          if (next != dragIndex) { HapticFeedback.selectionClick(); setState(() => dragIndex = next); }
        },
        onHorizontalDragEnd: (_) {
          final next = dragIndex;
          setState(() => dragIndex = null);
          if (next != null && next != widget.currentIndex) widget.onChanged(next);
        },
        onHorizontalDragCancel: () => setState(() => dragIndex = null),
        child: ClipRRect(borderRadius: BorderRadius.circular(32), child: BackdropFilter(
          enabled: blur > 0, filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(height: 64, padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: p.glassFill, borderRadius: BorderRadius.circular(32),
              border: Border.all(color: p.glassBorder)),
            child: Stack(children: [
              AnimatedPositioned(duration: animate ? LumiDesign.standard : Duration.zero, curve: Curves.easeOutCubic,
                left: index * width, top: 0, bottom: 0, width: width,
                child: DecoratedBox(decoration: BoxDecoration(color: p.accent.withValues(alpha: p.isDark ? .22 : .12),
                  borderRadius: BorderRadius.circular(26)))),
              Row(children: [
                for (var i = 0; i < widget.items.length; i++) Expanded(child: Semantics(
                  label: widget.items[i].$2, button: true, selected: i == widget.currentIndex,
                  child: InkWell(excludeFromSemantics: true, borderRadius: BorderRadius.circular(26),
                    onTap: () { if (i != widget.currentIndex) { HapticFeedback.selectionClick(); widget.onChanged(i); } },
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      AnimatedScale(
                        scale: !animate ? 1.0 : (dragIndex == i ? 1.16 : (i == index ? 1.06 : 1.0)),
                        duration: dragIndex != null ? const Duration(milliseconds: 60) : LumiDesign.quick,
                        curve: Curves.easeOutBack,
                        child: Icon(widget.items[i].$1, size: 22, color: i == index ? p.accentLight : p.ink2),
                      ),
                      const SizedBox(height: 3),
                      Text(widget.items[i].$2, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, height: 1.1, fontWeight: i == index ? FontWeight.w700 : FontWeight.w500,
                          color: i == index ? p.ink : p.ink2)),
                    ])))),
              ]),
            ])),
        )));
    });
  }
}
