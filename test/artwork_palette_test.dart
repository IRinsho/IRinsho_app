import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:irinsho_app/data/artwork_palette.dart';
import 'package:irinsho_app/theme/ir_theme.dart';

void main() {
  test('a substantial colored subject can outrank a neutral background', () {
    final pixels = ByteData(20 * 20 * 4);
    for (var i = 0; i < 400; i++) {
      final x = i % 20, y = i ~/ 20;
      final subject = x >= 5 && x < 15 && y >= 5 && y < 15;
      pixels.setUint8(i * 4, subject ? 210 : 170);
      pixels.setUint8(i * 4 + 1, subject ? 35 : 170);
      pixels.setUint8(i * 4 + 2, subject ? 45 : 170);
      pixels.setUint8(i * 4 + 3, 255);
    }
    final color = extractArtworkPalette(pixels, 20, 20)!.dominant;
    expect(color.r, greaterThan(color.g));
  });
  test('transparent images have no palette', () {
    expect(extractArtworkPalette(ByteData(16), 2, 2), isNull);
    expect(extractArtworkPalette(ByteData(3), 1, 1), isNull);
  });
  test('black borders do not dominate a colored image', () {
    final pixels = ByteData(12 * 12 * 4);
    for (var y = 0; y < 12; y++) {
      for (var x = 0; x < 12; x++) {
        final i = (y * 12 + x) * 4;
        final border = y < 2 || y >= 10;
        pixels.setUint8(i, border ? 0 : 15);
        pixels.setUint8(i + 1, border ? 0 : 155);
        pixels.setUint8(i + 2, border ? 0 : 175);
        pixels.setUint8(i + 3, 255);
      }
    }
    final palette = extractArtworkPalette(pixels, 12, 12)!;
    expect(palette.dominant.g, greaterThan(palette.dominant.r));
    expect(palette.dominant.b, greaterThan(palette.dominant.r));
    final copy = ArtworkPalette.fromJson(palette.toJson());
    expect(copy.dominant, palette.dominant);
  });
  test('theme text colors meet contrast on their surfaces', () {
    for (final p in [IrPalette.dark, IrPalette.light]) {
      for (final ink in [p.ink, p.ink2, p.ink3]) {
        final a = ink.computeLuminance(), b = p.bg.computeLuminance();
        final ratio = a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
        expect(ratio, greaterThanOrEqualTo(4.5));
      }
    }
  });
}
