import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Samples a small copy of the artwork for a readable accent color.
class ArtworkAccent extends StatefulWidget {
  final String url;
  final Color fallback;
  final Widget Function(BuildContext, Color) builder;

  const ArtworkAccent({super.key, required this.url, required this.builder,
    this.fallback = const Color(0xFFB3A6FF)});

  @override
  State<ArtworkAccent> createState() => _ArtworkAccentState();
}

class _ArtworkAccentState extends State<ArtworkAccent> {
  static final _cache = <String, Future<Color?>>{};
  Color? _color;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ArtworkAccent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _color = null;
      _load();
    }
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final url = widget.url;
    if (url.isEmpty) return;
    if (_cache.length >= 64 && !_cache.containsKey(url)) _cache.remove(_cache.keys.first);
    final color = await _cache.putIfAbsent(url, () => _sample(url));
    if (mounted && generation == _generation && color != null) setState(() => _color = color);
  }

  static Future<Color?> _sample(String url) async {
    final stream = NetworkImage(url).resolve(ImageConfiguration.empty);
    final completer = Completer<ImageInfo>();
    late ImageStreamListener listener;
    listener = ImageStreamListener((info, _) {
      if (!completer.isCompleted) { completer.complete(info); } else { info.dispose(); }
    }, onError: (Object error, StackTrace? stack) {
      if (!completer.isCompleted) completer.completeError(error, stack);
    });
    stream.addListener(listener);
    ImageInfo? info;
    ui.Image? small;
    ui.Picture? picture;
    try {
      info = await completer.future.timeout(const Duration(seconds: 15));
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawImageRect(info.image, Rect.fromLTWH(0, 0, info.image.width.toDouble(), info.image.height.toDouble()),
          const Rect.fromLTWH(0, 0, 24, 24), Paint()..filterQuality = FilterQuality.low);
      picture = recorder.endRecording();
      small = await picture.toImage(24, 24);
      final bytes = await small.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (bytes == null) return null;
      final bins = <int, double>{};
      for (var i = 0; i < bytes.lengthInBytes; i += 4) {
        final r = bytes.getUint8(i), g = bytes.getUint8(i + 1), b = bytes.getUint8(i + 2);
        final max = [r, g, b].reduce((a, b) => a > b ? a : b);
        final min = [r, g, b].reduce((a, b) => a < b ? a : b);
        if (max < 55 || max - min < 25) continue;
        final key = ((r ~/ 32) << 6) | ((g ~/ 32) << 3) | (b ~/ 32);
        bins[key] = (bins[key] ?? 0) + (max - min).toDouble();
      }
      if (bins.isEmpty) return null;
      final key = bins.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
      final color = Color.fromARGB(255, ((key >> 6) & 7) * 32 + 16, ((key >> 3) & 7) * 32 + 16, (key & 7) * 32 + 16);
      final hsl = HSLColor.fromColor(color);
      return hsl.withLightness(hsl.lightness.clamp(0.60, 0.76)).toColor();
    } catch (_) {
      return null;
    } finally {
      stream.removeListener(listener);
      info?.dispose();
      small?.dispose();
      picture?.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _color ?? widget.fallback);
}
