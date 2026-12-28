import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class QualityComparePage extends StatefulWidget {
  final Uint8List frame;
  final int initialTier;
  const QualityComparePage({super.key, required this.frame, required this.initialTier});
  @override
  State<QualityComparePage> createState() => _QualityComparePageState();
}

// CPU preview of the luminance-based sharpening filter, using one frozen frame.
Uint8List sharpenPreview((Uint8List, int, int, int) args) {
  final (src, width, height, tier) = args;
  final out = Uint8List.fromList(src);
  double lum(int i) => (src[i] * .2126 + src[i + 1] * .7152 + src[i + 2] * .0722);
  double smooth(double a, double b, double x) {
    final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }
  if (tier == 0) return out;
  final strength = [0.0, .65, 1.05, 1.45, 1.9][tier.clamp(0, 4)];
  for (var y = 1; y < height - 1; y++) {
    for (var x = 1; x < width - 1; x++) {
      final i = (y * width + x) * 4;
      final c = lum(i), n = lum(i - width * 4), s = lum(i + width * 4), w = lum(i - 4), e = lum(i + 4);
      final low = [c, n, s, w, e].reduce((a, b) => a < b ? a : b);
      final high = [c, n, s, w, e].reduce((a, b) => a > b ? a : b);
      final delta = ((c - (n + s + w + e) / 4) * strength * smooth(3, 26, high - low))
          .clamp(-(c - low) * .45, (high - c) * .45);
      for (var channel = 0; channel < 3; channel++) {
        out[i + channel] = (src[i + channel] + delta).round().clamp(0, 255);
      }
    }
  }
  return out;
}

class _QualityComparePageState extends State<QualityComparePage> {
  ui.Image? original, enhanced;
  late int tier = widget.initialTier.clamp(0, 4);
  double split = .5;
  bool busy = false, failed = false;
  int generation = 0;
  Uint8List? pixels;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.frame, targetWidth: 1280, allowUpscaling: false);
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (!mounted || data == null) { image.dispose(); return; }
      original = image;
      pixels = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      await _render();
    } catch (_) { if (mounted) setState(() => failed = true); }
  }

  Future<void> _render() async {
    final source = original, raw = pixels;
    if (source == null || raw == null) return;
    final current = ++generation;
    setState(() => busy = true);
    try {
      final bytes = await compute(sharpenPreview, (raw, source.width, source.height, tier));
      final completer = Completer<ui.Image>();
      ui.decodeImageFromPixels(bytes, source.width, source.height, ui.PixelFormat.rgba8888, completer.complete);
      final image = await completer.future;
      if (!mounted || current != generation) { image.dispose(); return; }
      setState(() { enhanced?.dispose(); enhanced = image; busy = false; });
    } catch (_) { if (mounted && current == generation) setState(() { busy = false; failed = true; }); }
  }

  @override
  void dispose() { original?.dispose(); enhanced?.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(backgroundColor: Colors.black,
    appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: const Text('同帧画质对比')),
    body: Column(children: [
      Expanded(child: original == null ? Center(child: failed ? const Text('无法读取当前画面', style: TextStyle(color: Colors.white)) : const CircularProgressIndicator())
        : LayoutBuilder(builder: (_, box) => InteractiveViewer(minScale: 1, maxScale: 4,
          child: Stack(fit: StackFit.expand, children: [
            RawImage(image: original, fit: BoxFit.contain),
            if (enhanced != null) ClipRect(clipper: _RightClip(split), child: RawImage(image: enhanced, fit: BoxFit.contain)),
            Positioned(left: box.maxWidth * split - 1, top: 0, bottom: 0, child: const ColoredBox(color: Colors.white, child: SizedBox(width: 2))),
          ])))),
      if (busy) const LinearProgressIndicator(),
      Padding(padding: const EdgeInsets.all(12), child: Column(children: [
        const Text('左侧原图 · 右侧锐化预览 · 双指缩放', style: TextStyle(color: Colors.white70)),
        Slider(value: split, onChanged: (v) => setState(() => split = v)),
        Wrap(spacing: 6, children: [for (var i = 0; i < 5; i++) ChoiceChip(
          label: Text(['关闭', '轻度', '标准', '强', '极强'][i]), selected: tier == i,
          onSelected: busy ? null : (_) { setState(() => tier = i); _render(); })]),
        const SizedBox(height: 8), const Text('本地亮度锐化模拟，最高 1280 像素宽。实际 mpv 输出可能不同。', style: TextStyle(color: Colors.white54, fontSize: 11)),
      ])),
    ]));
}

class _RightClip extends CustomClipper<Rect> {
  final double fraction;
  const _RightClip(this.fraction);
  @override
  Rect getClip(Size size) => Rect.fromLTRB(size.width * fraction, 0, size.width, size.height);
  @override
  bool shouldReclip(_RightClip oldClipper) => fraction != oldClipper.fraction;
}
