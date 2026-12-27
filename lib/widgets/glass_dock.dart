import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/ir_theme.dart';

class GlassDock extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onChanged;
  final double blurSigma;
  final bool springMotion;

  const GlassDock({
    super.key,
    required this.currentIndex,
    required this.onChanged,
    required this.blurSigma,
    required this.springMotion,
  });

  static const _items = [
    (Icons.home_rounded, '首页'),
    (Icons.article_rounded, '笔记'),
    (Icons.photo_library_rounded, '相册'),
    (Icons.timeline_rounded, '图谱'),
    (Icons.person_rounded, '我的'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    final duration = Duration(milliseconds: springMotion ? 360 : 0);
    final curve = springMotion ? const Cubic(0.21, 1.4, 0.42, 1.0) : Curves.linear;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: p.isDark ? const Color(0xB8000000) : const Color(0x1F18182E),
            blurRadius: 32,
            offset: const Offset(0, 12),
          ),
          if (p.isDark)
            BoxShadow(
              color: p.accent.withValues(alpha: 0.14),
              blurRadius: 24,
              spreadRadius: -4,
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: Container(
            height: 62,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: p.glassFill,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: p.glassBorder, width: 1),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: p.isDark
                    ? [
                        Colors.white.withValues(alpha: 0.08),
                        Colors.white.withValues(alpha: 0.01),
                      ]
                    : [
                        Colors.white.withValues(alpha: 0.85),
                        Colors.white.withValues(alpha: 0.48),
                      ],
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: List.generate(_items.length, (i) {
                final active = i == currentIndex;
                final (icon, label) = _items[i];
                return Expanded(
                  flex: active ? 15 : 10,
                  child: _DockItem(
                    icon: icon,
                    label: label,
                    active: active,
                    duration: duration,
                    curve: curve,
                    springMotion: springMotion,
                    onTap: () => onChanged(i),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool active;
  final Duration duration;
  final Curve curve;
  final bool springMotion;
  final VoidCallback onTap;

  const _DockItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.duration,
    required this.curve,
    required this.springMotion,
    required this.onTap,
  });

  @override
  State<_DockItem> createState() => _DockItemState();
}

class _DockItemState extends State<_DockItem> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: widget.onTap,
      child: Center(
        child: AnimatedScale(
          scale: _down && widget.springMotion ? 0.88 : 1.0,
          duration: Duration(milliseconds: widget.springMotion ? (_down ? 80 : 280) : 0),
          curve: _down ? Curves.easeOut : Curves.easeOutBack,
          child: AnimatedContainer(
            duration: widget.duration,
            curve: widget.curve,
            height: 44,
            padding: EdgeInsets.symmetric(horizontal: widget.active ? 14 : 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              gradient: widget.active
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: p.isDark
                          ? [
                              p.accent.withValues(alpha: 0.38),
                              p.accentLight.withValues(alpha: 0.18),
                            ]
                          : [
                              p.accent.withValues(alpha: 0.16),
                              p.accentLight.withValues(alpha: 0.08),
                            ],
                    )
                  : null,
              border: widget.active
                  ? Border.all(
                      color: p.accentLight.withValues(alpha: p.isDark ? 0.55 : 0.4),
                    )
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedScale(
                  scale: widget.active ? 1.08 : 1.0,
                  duration: widget.duration,
                  curve: widget.curve,
                  child: Icon(
                    widget.icon,
                    size: 19,
                    color: widget.active ? (p.isDark ? Colors.white : p.accent) : p.ink3,
                  ),
                ),
                AnimatedSize(
                  duration: widget.duration,
                  curve: widget.curve,
                  child: widget.active
                      ? Padding(
                          padding: const EdgeInsets.only(left: 5),
                          child: Text(
                            widget.label,
                            maxLines: 1,
                            overflow: TextOverflow.fade,
                            softWrap: false,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: p.isDark ? Colors.white : p.accent,
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
