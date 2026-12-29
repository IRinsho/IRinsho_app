import 'package:flutter/material.dart';

import '../theme/ir_theme.dart';

class MediaReveal extends StatelessWidget {
  final Widget child;
  final bool motion;
  final double delay;
  const MediaReveal({super.key, required this.child, required this.motion, this.delay = 0});
  @override
  Widget build(BuildContext context) {
    final enabled = motion && !MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(tween: Tween(begin: 0, end: 1),
      duration: enabled ? const Duration(milliseconds: 300) : Duration.zero,
      child: child, builder: (_, value, child) {
        final progress = Curves.easeOutCubic.transform(((value - delay) / (1 - delay)).clamp(0.0, 1.0));
        return Opacity(opacity: progress, child: Transform.translate(offset: Offset(0, (1 - progress) * 12), child: child));
      });
  }
}

class ArtworkZoom extends StatelessWidget {
  final Widget child;
  final bool motion;
  const ArtworkZoom({super.key, required this.child, required this.motion});

  @override
  Widget build(BuildContext context) {
    final enabled = motion && !MediaQuery.disableAnimationsOf(context);
    return ClipRect(child: TweenAnimationBuilder<double>(
      tween: Tween(begin: enabled ? 1.01 : 1, end: 1),
      duration: enabled ? const Duration(milliseconds: 300) : Duration.zero,
      curve: Curves.easeOutCubic, child: child,
      builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
    ));
  }
}

/// Keeps each page's state while fading between destinations.
class FadingIndexedStack extends StatelessWidget {
  final int index;
  final bool motion;
  final List<Widget> children;
  const FadingIndexedStack({super.key, required this.index, required this.motion, required this.children});

  @override
  Widget build(BuildContext context) {
    final duration = motion && !MediaQuery.disableAnimationsOf(context)
        ? const Duration(milliseconds: 220) : Duration.zero;
    return Stack(fit: StackFit.expand, children: [
      for (var i = 0; i < children.length; i++)
        AnimatedOpacity(duration: duration, curve: Curves.easeOut, opacity: i == index ? 1 : 0,
          child: IgnorePointer(ignoring: i != index, child: ExcludeSemantics(excluding: i != index,
            child: TickerMode(enabled: i == index, child: children[i])))),
    ]);
  }
}

class MediaSkeleton extends StatefulWidget {
  final bool motion;
  final bool hero;
  const MediaSkeleton({super.key, required this.motion, this.hero = false});

  @override
  State<MediaSkeleton> createState() => _MediaSkeletonState();
}

class _MediaSkeletonState extends State<MediaSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.motion && !MediaQuery.disableAnimationsOf(context)) { _controller.repeat(); }
    else { _controller.stop(); }
  }

  @override
  void didUpdateWidget(covariant MediaSkeleton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.motion != widget.motion) {
      if (widget.motion && !MediaQuery.disableAnimationsOf(context)) { _controller.repeat(); }
      else { _controller.stop(); }
    }
  }

  @override
  void dispose() { _controller.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    final fill = p.panel;
    final highlight = p.isDark ? const Color(0xFF353B50) : p.panelElevated;
    final blocks = widget.hero ? ColoredBox(color: fill) : SizedBox(
      height: 170,
      child: LayoutBuilder(builder: (_, constraints) {
        final count = (constraints.maxWidth / 192).floor().clamp(1, 10);
        return Row(children: [
          for (var i = 0; i < count; i++)
            Padding(padding: const EdgeInsets.only(right: 12), child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(width: 180, height: 105, decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(14))),
                const SizedBox(height: 9),
                Container(width: 110, height: 13, decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(6))),
              ],
            )),
        ]);
      }),
    );
    return RepaintBoundary(child: Semantics(label: '加载中', child: ExcludeSemantics(
      child: AnimatedBuilder(animation: _controller, builder: (_, __) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (rect) => LinearGradient(begin: Alignment(-3 + 6 * _controller.value, -0.3),
          end: Alignment(-1 + 6 * _controller.value, 0.3),
          colors: [fill, highlight, fill]).createShader(rect),
        child: blocks,
      )),
    )));
  }
}
