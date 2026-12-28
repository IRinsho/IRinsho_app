import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

/// Colors sampled from one image. Theme colors are derived separately.
class ArtworkPalette {
  final List<Color> candidates;
  final double confidence;
  const ArtworkPalette(this.candidates, this.confidence);

  Color get dominant => candidates.first;
  Color get secondary => candidates.length > 1 ? candidates[1] : dominant;
  Map<String, dynamic> toJson() => {
    'colors': candidates.map((c) => c.toARGB32()).toList(),
    'confidence': confidence,
  };
  factory ArtworkPalette.fromJson(Map<String, dynamic> json) => ArtworkPalette(
    (json['colors'] as List).whereType<int>().map(Color.new).toList(),
    (json['confidence'] as num).toDouble(),
  );

  Color surface(bool dark) => Color.lerp(
    dark ? const Color(0xFF101114) : const Color(0xFFF5F5F7),
    dominant, dark ? .16 : .10,
  )!;

  Color accentOn(Color background) => readableArtworkColor(dominant,
    darkSurface: background.computeLuminance() < .35, background: background);
}

class _Sample {
  final Color color;
  final double l, a, b, weight;
  const _Sample(this.color, this.l, this.a, this.b, this.weight);
  double distance(_Sample other) =>
    math.pow(l - other.l, 2).toDouble() + math.pow(a - other.a, 2).toDouble() +
    math.pow(b - other.b, 2).toDouble();
}

_Sample _sample(int r, int g, int b, double weight) {
  double linear(int v) {
    final x = v / 255;
    return x <= .04045 ? x / 12.92 : math.pow((x + .055) / 1.055, 2.4).toDouble();
  }
  final x = linear(r), y = linear(g), z = linear(b);
  final ll = math.pow(.4122214708*x + .5363325363*y + .0514459929*z, 1/3).toDouble();
  final mm = math.pow(.2119034982*x + .6806995451*y + .1073969566*z, 1/3).toDouble();
  final ss = math.pow(.0883024619*x + .2817188376*y + .6299787005*z, 1/3).toDouble();
  return _Sample(Color.fromARGB(255, r, g, b),
    .2104542553*ll + .7936177850*mm - .0040720468*ss,
    1.9779984951*ll - 2.4285922050*mm + .4505937099*ss,
    .0259040371*ll + .7827717662*mm - .8086757660*ss, weight);
}

/// Deterministic, spatially weighted clustering in OKLab.
/// The input is straight RGBA from a downsampled image.
ArtworkPalette? extractArtworkPalette(ByteData pixels, int width, int height) {
  if (width < 1 || height < 1 || pixels.lengthInBytes < width * height * 4) return null;
  int channel(int x, int y, int c) => pixels.getUint8((y * width + x) * 4 + c);
  bool darkRow(int y) {
    var n = 0;
    for (var x = 0; x < width; x++) {
      if (channel(x,y,3) < 32 || math.max(channel(x,y,0), math.max(channel(x,y,1),channel(x,y,2))) < 20) n++;
    }
    return n >= width * .94;
  }
  var top = 0, bottom = height - 1;
  while (top < height ~/ 5 && darkRow(top)) { top++; }
  while (bottom > height - 1 - height ~/ 5 && darkRow(bottom)) { bottom--; }
  final samples = <_Sample>[];
  for (var y = top; y <= bottom; y++) {
    for (var x = 0; x < width; x++) {
      final alpha = channel(x,y,3);
      if (alpha < 128) continue;
      final nx = (x + .5) / width * 2 - 1;
      final ny = (y - top + .5) / (bottom - top + 1) * 2 - 1;
      final center = math.max(0.0, 1 - (nx*nx + ny*ny) / 2);
      samples.add(_sample(channel(x,y,0), channel(x,y,1), channel(x,y,2), .65 + .7 * center));
    }
  }
  if (samples.isEmpty) return null;
  final centers = <_Sample>[samples[samples.length ~/ 2]];
  while (centers.length < 6) {
    _Sample? farthest;
    var best = 0.0;
    for (final s in samples) {
      final d = centers.map(s.distance).reduce(math.min) * s.weight;
      if (d > best) { best = d; farthest = s; }
    }
    if (farthest == null || best < .0025) break;
    centers.add(farthest);
  }
  List<List<_Sample>> groups = [];
  for (var iteration = 0; iteration < 8; iteration++) {
    groups = List.generate(centers.length, (_) => <_Sample>[]);
    for (final s in samples) {
      var index = 0;
      for (var i = 1; i < centers.length; i++) {
        if (s.distance(centers[i]) < s.distance(centers[index])) index = i;
      }
      groups[index].add(s);
    }
    centers.clear();
    for (final group in groups) {
      if (group.isEmpty) continue;
      var w = 0.0, r = 0.0, g = 0.0, b = 0.0;
      for (final s in group) {
        w += s.weight; r += s.color.r * 255 * s.weight;
        g += s.color.g * 255 * s.weight; b += s.color.b * 255 * s.weight;
      }
      centers.add(_sample((r/w).round(), (g/w).round(), (b/w).round(), w));
    }
  }
  if (centers.isEmpty) return null;
  final total = centers.fold<double>(0, (sum, s) => sum + s.weight);
  double rank(_Sample s) {
    final chroma = math.sqrt(s.a*s.a + s.b*s.b);
    final extreme = s.l < .13 || s.l > .96 ? .55 : 1.0;
    return s.weight * (1 + math.min(.55, chroma * 3)) * extreme;
  }
  centers.sort((a,b) => rank(b).compareTo(rank(a)));
  double chroma(_Sample s) => math.sqrt(s.a*s.a + s.b*s.b);
  // A neutral background can dominate the frame while a substantial colored
  // subject provides a more useful accent. Preserve genuinely monochrome art.
  final first = centers.first;
  if (chroma(first) < .045 || first.l < .13 || first.l > .96) {
    final colored = centers.where((s) => chroma(s) >= .075 &&
      s.l >= .18 && s.l <= .92 && s.weight / total >= .12).toList()
      ..sort((a, b) => rank(b).compareTo(rank(a)));
    if (colored.isNotEmpty) {
      final selected = colored.first;
      centers.remove(selected);
      centers.insert(0, selected);
    }
  }
  return ArtworkPalette(centers.map((s) => s.color).toList(), (centers.first.weight / total).clamp(0.0, 1.0));
}

Color readableArtworkColor(Color color, {required bool darkSurface, Color? background}) {
  final bg = background ?? (darkSurface ? const Color(0xFF101114) : const Color(0xFFF5F5F7));
  var hsl = HSLColor.fromColor(color);
  for (var i = 0; i < 32; i++) {
    final c = hsl.toColor();
    final a = c.computeLuminance(), b = bg.computeLuminance();
    if ((math.max(a,b) + .05) / (math.min(a,b) + .05) >= 4.5) return c;
    hsl = hsl.withLightness((hsl.lightness + (darkSurface ? .03 : -.03)).clamp(0.0, 1.0));
  }
  return darkSurface ? Colors.white : const Color(0xFF18191D);
}
