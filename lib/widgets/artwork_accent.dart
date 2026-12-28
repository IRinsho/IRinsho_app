import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Samples a small copy of the artwork for a readable accent color.
class ArtworkAccent extends StatefulWidget {
  final String url;
  final Color fallback;
  final bool? onDarkSurface;
  final Widget Function(BuildContext, Color) builder;

  const ArtworkAccent({super.key, required this.url, required this.builder, this.onDarkSurface,
    this.fallback = const Color(0xFF6B5BFF)});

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
      return selectArtworkColor(bytes);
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
  Widget build(BuildContext context) => widget.builder(context, readableArtworkColor(
    _color ?? widget.fallback, darkSurface: widget.onDarkSurface ?? Theme.of(context).brightness == Brightness.dark,
  ));
}

/// Groups nearby hues so compression noise and isolated bright pixels have less influence.
Color? selectArtworkColor(ByteData pixels) {
  final weights = List<double>.filled(24, 0);
  final red = List<double>.filled(24, 0), green = List<double>.filled(24, 0), blue = List<double>.filled(24, 0);
  for (var i = 0; i + 3 < pixels.lengthInBytes; i += 4) {
    if (pixels.getUint8(i + 3) < 200) continue;
    final r = pixels.getUint8(i), g = pixels.getUint8(i + 1), b = pixels.getUint8(i + 2);
    final hsl = HSLColor.fromColor(Color.fromARGB(255, r, g, b));
    if (hsl.saturation < 0.18 || hsl.lightness < 0.12 || hsl.lightness > 0.90) continue;
    final bin = (hsl.hue / 15).floor() % 24;
    final weight = hsl.saturation * (1 - (hsl.lightness - 0.52).abs());
    weights[bin] += weight;
    red[bin] += r * weight; green[bin] += g * weight; blue[bin] += b * weight;
  }
  var best = 0;
  for (var i = 1; i < weights.length; i++) { if (weights[i] > weights[best]) best = i; }
  if (weights[best] == 0) return null;
  return Color.fromARGB(255, (red[best] / weights[best]).round(),
    (green[best] / weights[best]).round(), (blue[best] / weights[best]).round());
}

Color readableArtworkColor(Color color, {required bool darkSurface}) {
  final background = darkSurface ? const Color(0xFF0E1428) : const Color(0xFFF5F5FA);
  var hsl = HSLColor.fromColor(color);
  for (var i = 0; i < 24; i++) {
    final result = hsl.toColor();
    final a = result.computeLuminance(), b = background.computeLuminance();
    if ((a > b ? (a + 0.05) / (b + 0.05) : (b + 0.05) / (a + 0.05)) >= 4.5) return result;
    hsl = hsl.withLightness((hsl.lightness + (darkSurface ? 0.035 : -0.035)).clamp(0.0, 1.0));
  }
  return darkSurface ? Colors.white : const Color(0xFF202331);
}
