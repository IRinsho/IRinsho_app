import 'dart:math' as math;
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

  const GlassDock({
    super.key,
    required this.currentIndex,
    required this.onChanged,
    required this.blurSigma,
    required this.springMotion,
    this.items = _items,
  });

  static const _items = [
    (Icons.home_rounded, '首页'),
    (Icons.article_rounded, '笔记'),
    (Icons.live_tv_rounded, '番剧'),
    (Icons.photo_library_rounded, '相册'),
    (Icons.person_rounded, '我的'),
  ];

  @override
  State<GlassDock> createState() => _GlassDockState();
}

class _GlassDockState extends State<GlassDock> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  double _fromPos = 0;
  double _toPos = 0;
  double? _dragPos;
  bool _pointerDown = false;
  bool _dragging = false;
  double _downX = 0;
  int? _lastHapticIndex;

  double get _currentPos {
    if (_dragPos != null) return _dragPos!;
    return lerpDouble(_fromPos, _toPos, _ctrl.value) ?? widget.currentIndex.toDouble();
  }

  @override
  void initState() {
    super.initState();
    _fromPos = widget.currentIndex.toDouble();
    _toPos = widget.currentIndex.toDouble();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant GlassDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && oldWidget.currentIndex != widget.currentIndex) {
      _animateTo(widget.currentIndex.toDouble());
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _animateTo(double target) {
    _fromPos = _currentPos;
    _toPos = target;
    _ctrl.duration = Duration(milliseconds: widget.springMotion ? 420 : 120);
    _ctrl.forward(from: 0);
  }

  double _localXToPos(double localX, double width) {
    const pad = 6.0;
    final usable = math.max(1.0, width - pad * 2);
    final slotW = usable / widget.items.length;
    final raw = ((localX - pad) / slotW) - 0.5;
    return raw.clamp(0.0, (widget.items.length - 1).toDouble());
  }

  void _handlePointerDown(PointerDownEvent e, double width) {
    _pointerDown = true;
    _dragging = false;
    _downX = e.localPosition.dx;
    _lastHapticIndex = _localXToPos(e.localPosition.dx, width).round();
  }

  void _handlePointerMove(PointerMoveEvent e, double width) {
    if (!_pointerDown) return;
    final dx = (e.localPosition.dx - _downX).abs();
    if (!_dragging && dx < 6.0) return;

    final pos = _localXToPos(e.localPosition.dx, width);
    final nearest = pos.round();
    if (_lastHapticIndex != nearest) {
      _lastHapticIndex = nearest;
      HapticFeedback.selectionClick();
    }
    setState(() {
      _dragging = true;
      _dragPos = pos;
    });
  }

  void _handlePointerEnd(double localX, double width) {
    if (!_pointerDown) return;
    _pointerDown = false;

    final pos = _localXToPos(localX, width);
    final target = pos.round().clamp(0, widget.items.length - 1);
    final startPos = _dragging ? (_dragPos ?? _currentPos) : _currentPos;

    setState(() {
      _dragging = false;
      _dragPos = null;
      _fromPos = startPos;
      _toPos = target.toDouble();
    });
    _ctrl.duration = Duration(milliseconds: widget.springMotion ? 420 : 120);
    _ctrl.forward(from: 0);

    if (target != widget.currentIndex) {
      HapticFeedback.lightImpact();
      widget.onChanged(target);
    }
  }

  void _handlePointerCancel() {
    if (!_pointerDown && !_dragging) return;
    _pointerDown = false;
    final startPos = _dragPos ?? _currentPos;
    final target = widget.currentIndex.toDouble();
    setState(() {
      _dragging = false;
      _dragPos = null;
      _fromPos = startPos;
      _toPos = target;
    });
    _ctrl.duration = Duration(milliseconds: widget.springMotion ? 360 : 120);
    _ctrl.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    final count = widget.items.length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final dockWidth = constraints.maxWidth;
        const pad = 6.0;
        final innerW = math.max(1.0, dockWidth - pad * 2);
        final slotW = innerW / count;

        return AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) {
            final curvedT = widget.springMotion
                ? Curves.easeOutBack.transform(_ctrl.value)
                : _ctrl.value;
            final velocityStretch = widget.springMotion
                ? (math.sin(_ctrl.value * math.pi) * 10.0)
                : 0.0;
            final lensPos = _dragPos ?? (lerpDouble(_fromPos, _toPos, curvedT) ?? _toPos);
            final lensNorm = count > 1 ? lensPos / (count - 1) : 0.5;
            final pillStretch = (_dragging && widget.springMotion ? 12.0 : 0.0) + velocityStretch;
            final pillW = slotW + 8 + pillStretch;
            final pillLeft = (pad + (lensPos + 0.5) * slotW - pillW / 2)
                .clamp(pad - 2.0, dockWidth - pad - pillW + 2.0);
            final specularIntensity = _dragging ? 1.0 : 0.52;

            // 使用原始 Listener 避免子项 onTap 竞争导致无法拖动；
            // 拖动过程中仅实时更新透镜与镜面高光，松手后再切换页面保证丝滑零掉帧。
            return Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => _handlePointerDown(e, dockWidth),
              onPointerMove: (e) => _handlePointerMove(e, dockWidth),
              onPointerUp: (e) => _handlePointerEnd(e.localPosition.dx, dockWidth),
              onPointerCancel: (_) => _handlePointerCancel(),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: p.isDark ? const Color(0xC2000000) : const Color(0x2216162E),
                      blurRadius: 34,
                      offset: const Offset(0, 14),
                    ),
                    BoxShadow(
                      color: p.accent.withValues(alpha: _dragging ? 0.30 : (p.isDark ? 0.16 : 0.10)),
                      blurRadius: _dragging ? 34 : 24,
                      spreadRadius: -3,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: BackdropFilter(
                    enabled: !MediaQuery.highContrastOf(context) && widget.blurSigma > 0,
                    filter: ImageFilter.blur(
                      sigmaX: widget.blurSigma + (_dragging ? 4 : 0),
                      sigmaY: widget.blurSigma + (_dragging ? 4 : 0),
                    ),
                    child: CustomPaint(
                      foregroundPainter: _SpecularRimPainter(
                        lensNorm: lensNorm,
                        intensity: specularIntensity,
                        isDark: p.isDark,
                      ),
                      child: Container(
                        height: 64,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: p.isDark
                                ? [
                                    const Color(0xF22B2B3D),
                                    const Color(0xF211111C),
                                    Color.alphaBlend(p.accent.withValues(alpha: 0.12), const Color(0xF211111C)),
                                  ]
                                : [
                                    Colors.white.withValues(alpha: 0.90),
                                    const Color(0xE0F4F6FC),
                                    Colors.white.withValues(alpha: 0.78),
                                  ],
                          ),
                        ),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            // 液态玻璃滑动透镜胶囊（果冻弹性伸缩 + 无延迟跟随手指）
                            Positioned(
                              left: pillLeft,
                              top: 6,
                              bottom: 6,
                              width: pillW,
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: p.isDark
                                        ? [
                                            Colors.white.withValues(alpha: _dragging ? 0.34 : 0.22),
                                            p.accent.withValues(alpha: _dragging ? 0.42 : 0.28),
                                            Colors.white.withValues(alpha: _dragging ? 0.18 : 0.08),
                                          ]
                                        : [
                                            Colors.white.withValues(alpha: 0.98),
                                            p.accent.withValues(alpha: _dragging ? 0.26 : 0.15),
                                            Colors.white.withValues(alpha: 0.88),
                                          ],
                                  ),
                                  border: Border.all(
                                    width: _dragging ? 1.35 : 1.0,
                                    color: p.isDark
                                        ? Colors.white.withValues(alpha: _dragging ? 0.62 : 0.30)
                                        : Colors.white.withValues(alpha: 0.98),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: p.accent.withValues(alpha: _dragging ? 0.46 : 0.26),
                                      blurRadius: _dragging ? 22 : 14,
                                      spreadRadius: -2,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            // 图标 + 中心放大透镜变形 + 活跃指示光点
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: pad),
                              child: Row(
                                children: List.generate(count, (i) {
                                  final (icon, label) = widget.items[i];
                                  final dist = (i - lensPos).abs();
                                  final focus = (1.0 - (dist / 1.2)).clamp(0.0, 1.0);
                                  final eased = Curves.easeOutCubic.transform(focus);
                                  final scale = 1.0 + eased * (_dragging ? 0.30 : 0.17);
                                  final liftY = -eased * (_dragging ? 4.4 : 2.0);
                                  final isNearest = i == lensPos.round();
                                  final activeColor = p.isDark ? Colors.white : p.accent;
                                  final idleColor = p.ink3;
                                  final itemColor = Color.lerp(idleColor, activeColor, eased)!;

                                  return Expanded(
                                    child: Semantics(
                                      label: label,
                                      button: true,
                                      selected: i == widget.currentIndex,
                                      onTap: () => widget.onChanged(i),
                                      excludeSemantics: true,
                                      child: Center(
                                      child: Transform.translate(
                                        offset: Offset(0, liftY),
                                        child: Transform.scale(
                                          scale: scale,
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              Icon(icon, size: 20, color: itemColor),
                                              const SizedBox(height: 2),
                                              Text(
                                                label,
                                                maxLines: 1,
                                                softWrap: false,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  height: 1.0,
                                                  fontWeight: isNearest ? FontWeight.w700 : FontWeight.w500,
                                                  color: itemColor.withValues(alpha: 0.65 + eased * 0.35),
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              AnimatedOpacity(
                                                duration: const Duration(milliseconds: 220),
                                                opacity: isNearest ? 0.92 : 0.0,
                                                child: Container(
                                                  width: 4,
                                                  height: 4,
                                                  decoration: BoxDecoration(
                                                    shape: BoxShape.circle,
                                                    color: p.isDark ? Colors.white : p.accent,
                                                    boxShadow: [
                                                      BoxShadow(
                                                        color: p.accent.withValues(alpha: 0.65),
                                                        blurRadius: 6,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      ),
                                    ),
                                  );
                                }),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/* ---------------- 边缘镜面反射高光描边 ---------------- */

class _SpecularRimPainter extends CustomPainter {
  final double lensNorm;
  final double intensity;
  final bool isDark;

  _SpecularRimPainter({
    required this.lensNorm,
    required this.intensity,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0.6, 0.6, size.width - 1.2, size.height - 1.2);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(size.height / 2));

    final centerAlignX = -1.0 + lensNorm * 2.0;
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2 + intensity * 0.6
      ..shader = LinearGradient(
        begin: Alignment(centerAlignX - 0.55, -1.0),
        end: Alignment(centerAlignX + 0.55, 1.0),
        colors: [
          Colors.white.withValues(alpha: (isDark ? 0.68 : 0.98) * intensity + 0.14),
          Colors.white.withValues(alpha: isDark ? 0.12 : 0.38),
          Colors.white.withValues(alpha: (isDark ? 0.42 : 0.72) * intensity + 0.08),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect, rimPaint);

    final edgePaintLeft = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.92, -0.35),
        radius: 0.48,
        colors: [
          Colors.white.withValues(alpha: 0.36 * intensity * (1.15 - lensNorm * 0.65)),
          Colors.transparent,
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect, edgePaintLeft);

    final edgePaintRight = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.92, -0.35),
        radius: 0.48,
        colors: [
          Colors.white.withValues(alpha: 0.36 * intensity * (0.5 + lensNorm * 0.65)),
          Colors.transparent,
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect, edgePaintRight);
  }

  @override
  bool shouldRepaint(covariant _SpecularRimPainter oldDelegate) {
    return oldDelegate.lensNorm != lensNorm ||
        oldDelegate.intensity != intensity ||
        oldDelegate.isDark != isDark;
  }
}
