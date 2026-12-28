import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:irinsho_app/data/subtitle_index.dart';
import 'package:irinsho_app/pages/quality_compare_page.dart';

void main() {
  test('parses SRT and WebVTT cues with markup and CRLF', () {
    final cues = SubtitleIndex.parse('1\r\n00:01:02,500 --> 00:01:04,000\r\n<i>你好</i>\r\n世界\r\n\r\n2\r\n00:02:00,000 --> 00:02:03,000\r\n再见');
    expect(cues.length, 2);
    expect(cues.first.start, const Duration(milliseconds: 62500));
    expect(cues.first.text, '你好 世界');
    final vtt = SubtitleIndex.parse('WEBVTT\n\n00:03.250 --> 00:05.000\nHello');
    expect(vtt.single.start, const Duration(milliseconds: 3250));
  });
  test('preview leaves flat pixels and disabled mode unchanged', () {
    final pixels = Uint8List.fromList(List<int>.generate(36, (i) => i % 4 == 3 ? 255 : 100));
    expect(sharpenPreview((pixels, 3, 3, 0)), pixels);
    expect(sharpenPreview((pixels, 3, 3, 4)), pixels);
  });
}
