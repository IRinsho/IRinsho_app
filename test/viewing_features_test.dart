import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:irinsho_app/data/viewing_store.dart';
import 'package:irinsho_app/widgets/artwork_accent.dart';

void main() {
  test('artwork sampling ignores neutral and transparent pixels', () {
    final pixels = ByteData(16);
    for (var i = 0; i < 2; i++) {
      pixels.setUint8(i * 4, 220); pixels.setUint8(i * 4 + 1, 30);
      pixels.setUint8(i * 4 + 2, 40); pixels.setUint8(i * 4 + 3, 255);
    }
    pixels.setUint8(8, 180); pixels.setUint8(9, 180); pixels.setUint8(10, 180); pixels.setUint8(11, 255);
    pixels.setUint8(12, 0); pixels.setUint8(13, 255); pixels.setUint8(14, 0); pixels.setUint8(15, 0);
    expect(selectArtworkColor(pixels), const Color.fromARGB(255, 220, 30, 40));
  });

  test('accent remains readable on light and dark surfaces', () {
    for (final dark in [false, true]) {
      final color = readableArtworkColor(const Color(0xFFFFFF00), darkSurface: dark);
      final bg = (dark ? const Color(0xFF0E1428) : const Color(0xFFF5F5FA)).computeLuminance();
      final fg = color.computeLuminance();
      final ratio = fg > bg ? (fg + 0.05) / (bg + 0.05) : (bg + 0.05) / (fg + 0.05);
      expect(ratio, greaterThanOrEqualTo(4.5));
    }
  });

  test('viewing entries and statistics persist locally', () async {
    SharedPreferences.setMockInitialValues({});
    final store = ViewingStore.instance;
    await store.load(usePreferences: true);
    await store.add(ViewingEntry(id: 'one', itemId: 'item', title: 'Episode', series: 'Series',
      kind: 'journal', createdAt: DateTime(2026, 1, 2), positionMs: 1234, note: 'note', rating: 4));
    await store.record(itemId: 'item', title: 'Episode', series: 'Series', seconds: 20,
      genres: ['动画'], date: DateTime(2026, 1, 2));
    await store.load(usePreferences: true);
    expect(store.entries.single.note, 'note');
    expect(store.stats.single.seconds, 20);
    expect(store.stats.single.genres, ['动画']);
  });
}
