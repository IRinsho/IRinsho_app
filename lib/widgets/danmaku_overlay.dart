import 'package:flutter/material.dart';

import '../data/dandanplay_service.dart';

class DanmakuOverlay extends StatelessWidget {
  final List<DanmakuComment> comments;
  final Duration position;
  final bool enabled;
  final double opacity;
  final double fontScale;

  const DanmakuOverlay({
    super.key,
    required this.comments,
    required this.position,
    required this.enabled,
    required this.opacity,
    required this.fontScale,
  });

  static const double _scrollDurationSec = 7.5;
  static const double _fixedDurationSec = 4.0;
  static const int _laneCount = 9;

  @override
  Widget build(BuildContext context) {
    if (!enabled || comments.isEmpty) return const SizedBox.shrink();

    final nowSec = position.inMilliseconds / 1000.0;
    final windowStart = nowSec - _scrollDurationSec;

    return IgnorePointer(
      child: Opacity(
        opacity: opacity.clamp(0.15, 1.0),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final height = constraints.maxHeight;
            if (width <= 0 || height <= 0) return const SizedBox.shrink();

            final fontSize = 15.5 * fontScale.clamp(0.75, 1.5);
            final lineHeight = fontSize * 1.48;
            final maxLanes = ((height * 0.72) / lineHeight).floor().clamp(3, _laneCount);

            final active = <Widget>[];
            final startIdx = _lowerBound(comments, windowStart);

            for (var i = startIdx; i < comments.length; i++) {
              final c = comments[i];
              if (c.timeSec > nowSec) break;
              final age = nowSec - c.timeSec;
              if (age < 0) continue;

              // 限制同屏渲染上限以保持 60fps 流畅度
              if (active.length >= 42) break;

              final textWidget = Text(
                c.text,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  color: c.color,
                  fontSize: fontSize,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                  shadows: const [
                    Shadow(color: Color(0xCC000000), blurRadius: 3, offset: Offset(0, 1)),
                    Shadow(color: Color(0x99000000), blurRadius: 6, offset: Offset(0, 0)),
                  ],
                ),
              );

              if (c.mode == 5 && age <= _fixedDurationSec) {
                // 顶部固定弹幕
                final lane = i % 3;
                active.add(
                  Positioned(
                    top: 12.0 + lane * lineHeight,
                    left: 0,
                    right: 0,
                    child: Center(child: textWidget),
                  ),
                );
              } else if (c.mode == 4 && age <= _fixedDurationSec) {
                // 底部固定弹幕
                final lane = i % 2;
                active.add(
                  Positioned(
                    bottom: 18.0 + lane * lineHeight,
                    left: 0,
                    right: 0,
                    child: Center(child: textWidget),
                  ),
                );
              } else if (c.mode != 4 && c.mode != 5 && age <= _scrollDurationSec) {
                // 滚动弹幕
                final progress = age / _scrollDurationSec;
                final approxTextW = c.text.length * fontSize * 0.96 + 24;
                final x = width - progress * (width + approxTextW);
                final lane = (i * 7 + (c.text.hashCode.abs() % 3)) % maxLanes;
                active.add(
                  Positioned(
                    top: 14.0 + lane * lineHeight,
                    left: x,
                    child: textWidget,
                  ),
                );
              }
            }

            return Stack(clipBehavior: Clip.hardEdge, children: active);
          },
        ),
      ),
    );
  }

  int _lowerBound(List<DanmakuComment> list, double target) {
    var lo = 0;
    var hi = list.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (list[mid].timeSec < target) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }
}
