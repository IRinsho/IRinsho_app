import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/artwork_palette.dart';
export '../data/artwork_palette.dart';

class ArtworkResult {
  final ArtworkPalette? palette;
  final String status;
  final int milliseconds;
  const ArtworkResult(this.palette, this.status, this.milliseconds);
}

Map<String, dynamic>? _extract(Map<String, dynamic> data) {
  final bytes = data['bytes'] as Uint8List;
  return extractArtworkPalette(ByteData.sublistView(bytes), data['width'] as int, data['height'] as int)?.toJson();
}

class ArtworkColors {
  static final _memory = <String, ({Future<ArtworkResult> future, DateTime time})>{};
  static String _hash(String url) => sha256.convert(utf8.encode(url)).toString();
  static String _key(String url) => 'art_palette_v3_${_hash(url)}';
  // Keep existing manual choices across algorithm revisions.
  static String _overrideKey(String url) => 'override_art_palette_v2_${_hash(url)}';
  static ImageProvider<Object> _sampleImage(String url) => ResizeImage(NetworkImage(url),
    width: 192, height: 192, policy: ResizeImagePolicy.fit);

  static Future<ArtworkResult> load(String url, {bool refresh = false, bool automatic = false}) {
    if (url.isEmpty) return Future.value(const ArtworkResult(null, '无图片地址', 0));
    final memoryKey = '${automatic ? 'auto' : 'display'}|$url';
    if (refresh) { _memory.remove('auto|$url'); _memory.remove('display|$url'); }
    final cached = _memory[memoryKey];
    if (cached != null && DateTime.now().difference(cached.time) < const Duration(days: 7)) return cached.future;
    if (_memory.length >= 64) _memory.remove(_memory.keys.first);
    late final Future<ArtworkResult> future;
    future = _load(url, refresh, automatic).then((result) {
      if (result.palette == null && identical(_memory[memoryKey]?.future, future)) _memory.remove(memoryKey);
      return result;
    });
    _memory[memoryKey] = (future: future, time: DateTime.now());
    return future;
  }

  static Future<ArtworkResult> _load(String url, bool refresh, bool automatic) async {
    final watch = Stopwatch()..start();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (refresh) {
        await _sampleImage(url).evict();
        await NetworkImage(url).evict();
        await ResizeImage(NetworkImage(url), width: 480).evict();
        await ResizeImage(NetworkImage(url), width: 960).evict();
      }
      final key = _key(url);
      final override = automatic ? null : prefs.getInt(_overrideKey(url));
      if (override != null) {
        return ArtworkResult(ArtworkPalette([Color(override)], 1), '手动选色', watch.elapsedMilliseconds);
      }
      if (!refresh) {
        try {
          final saved = jsonDecode(prefs.getString(key) ?? '{}') as Map<String, dynamic>;
          if (saved['time'] is int && DateTime.now().millisecondsSinceEpoch - (saved['time'] as int) < const Duration(days: 7).inMilliseconds) {
            final palette = ArtworkPalette.fromJson(saved);
            if (palette.candidates.isNotEmpty) return ArtworkResult(palette, '本地缓存', watch.elapsedMilliseconds);
          }
        } catch (_) {}
      }
      final stream = _sampleImage(url).resolve(ImageConfiguration.empty);
      final ready = Completer<ImageInfo>();
      final listener = ImageStreamListener((info, _) {
        if (!ready.isCompleted) { ready.complete(info); } else { info.dispose(); }
      }, onError: (Object error, StackTrace? stack) {
        if (!ready.isCompleted) ready.completeError(error, stack);
      });
      stream.addListener(listener);
      ImageInfo? info;
      ui.Image? image;
      ui.Picture? picture;
      try {
        info = await ready.future.timeout(const Duration(seconds: 15));
        final source = Size(info.image.width.toDouble(), info.image.height.toDouble());
        final fitted = applyBoxFit(BoxFit.contain, source, const Size(48, 48));
        final width = fitted.destination.width.round().clamp(1, 48);
        final height = fitted.destination.height.round().clamp(1, 48);
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawImageRect(info.image, Offset.zero & source,
          Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()), Paint()..filterQuality = FilterQuality.medium);
        picture = recorder.endRecording();
        image = await picture.toImage(width, height);
        final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
        if (data == null) return ArtworkResult(null, '无法读取像素', watch.elapsedMilliseconds);
        final json = await compute(_extract, {'bytes': data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), 'width': width, 'height': height});
        if (json == null) return ArtworkResult(null, '无可用像素', watch.elapsedMilliseconds);
        final palette = ArtworkPalette.fromJson(json);
        try {
          final keys = prefs.getKeys().where((k) => k.startsWith('art_palette_v3_')).toList();
          if (keys.length >= 160 && !keys.contains(key)) await prefs.remove(keys.first);
          await prefs.setString(key, jsonEncode({...json, 'time': DateTime.now().millisecondsSinceEpoch}));
        } catch (_) {}
        return ArtworkResult(palette, '提取成功', watch.elapsedMilliseconds);
      } finally {
        stream.removeListener(listener);
        info?.dispose(); image?.dispose(); picture?.dispose();
      }
    } on TimeoutException {
      return ArtworkResult(null, '图片加载超时', watch.elapsedMilliseconds);
    } catch (_) {
      return ArtworkResult(null, '图片加载或取色失败', watch.elapsedMilliseconds);
    }
  }

  static Future<void> setOverride(String url, Color? color) async {
    if (url.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final key = _overrideKey(url);
    if (color == null) { await prefs.remove(key); } else { await prefs.setInt(key, color.toARGB32()); }
    _memory.remove('display|$url');
  }

  static Future<Color?> overrideColor(String url) async {
    final value = (await SharedPreferences.getInstance()).getInt(_overrideKey(url));
    return value == null ? null : Color(value);
  }

  static Future<void> clear() async {
    _memory.clear();
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().where((k) => k.startsWith('art_palette_v2_') || k.startsWith('art_palette_v3_')).toList()) {
      await prefs.remove(key);
    }
  }
}

/// Compatibility for consumers that only need a theme-adjusted accent.
class ArtworkAccent extends StatefulWidget {
  final String url;
  final Color fallback;
  final bool? onDarkSurface;
  final String mode;
  final Color fixedColor;
  final bool rawColor;
  final Widget Function(BuildContext, Color) builder;
  const ArtworkAccent({super.key, required this.url, required this.builder, this.onDarkSurface,
    this.mode = 'auto', this.fixedColor = const Color(0xFF7775FF), this.rawColor = false,
    this.fallback = const Color(0xFF777982)});
  @override
  State<ArtworkAccent> createState() => _ArtworkAccentState();
}

class _ArtworkAccentState extends State<ArtworkAccent> {
  ArtworkPalette? _palette;
  int _generation = 0;
  @override
  void initState() { super.initState(); _load(); }
  @override
  void didUpdateWidget(covariant ArtworkAccent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url || oldWidget.mode != widget.mode) { _palette = null; _load(); }
  }
  Future<void> _load() async {
    final generation = ++_generation;
    if (widget.mode != 'auto') return;
    final result = await ArtworkColors.load(widget.url);
    if (mounted && generation == _generation) setState(() => _palette = result.palette);
  }
  @override
  Widget build(BuildContext context) {
    final dark = widget.onDarkSurface ?? Theme.of(context).brightness == Brightness.dark;
    final color = switch (widget.mode) {
      'brand' => const Color(0xFF7775FF),
      'neutral' => const Color(0xFF858791),
      'custom' => widget.fixedColor,
      _ => _palette?.dominant ?? widget.fallback,
    };
    return widget.builder(context, widget.rawColor ? color : readableArtworkColor(color, darkSurface: dark));
  }
}

Color? selectArtworkColor(ByteData pixels) =>
    extractArtworkPalette(pixels, pixels.lengthInBytes ~/ 4, 1)?.dominant;
