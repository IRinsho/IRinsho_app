import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:irinsho_app/data/home_layout.dart';
import 'package:irinsho_app/data/navigation_layout.dart';
import 'package:irinsho_app/widgets/artwork_accent.dart';

void main() {
  test('artwork colors ignore transparent and neutral pixels', () {
    final pixels = ByteData.sublistView(Uint8List.fromList([
      0, 0, 0, 0, 255, 255, 255, 255, 128, 128, 128, 255,
      10, 180, 190, 255, 10, 180, 190, 255, 220, 30, 20, 255,
    ]));
    final color = selectArtworkColor(pixels)!;
    expect(color.g, greaterThan(color.r));
    expect(color.b, greaterThan(color.r));
    expect(selectArtworkColor(ByteData(4)), isNull);
  });

  test('accent remains readable on both surfaces', () {
    for (final dark in [true, false]) {
      final color = readableArtworkColor(const Color(0xFF008688), darkSurface: dark);
      final a = color.computeLuminance();
      final b = (dark ? const Color(0xFF0E1428) : const Color(0xFFF5F5FA)).computeLuminance();
      final contrast = a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
      expect(contrast, greaterThanOrEqualTo(4.5));
    }
  });

  test('home ordering respects adaptive setting and keeps every section', () {
    final layout = HomeLayout.instance;
    final original = layout.adaptive;
    layout.adaptive = true;
    final order = layout.effectiveOrder(DateTime(2026, 12, 28, 20), hasResume: true);
    expect(order.first, 'resume');
    expect(order.toSet(), HomeLayout.defaults.toSet());
    layout.adaptive = false;
    expect(layout.effectiveOrder(DateTime(2026, 12, 28), hasResume: false), layout.order);
    layout.adaptive = original;
    expect(NavigationLayout.defaults.every(NavigationLayout.destinations.containsKey), isTrue);
  });
}
