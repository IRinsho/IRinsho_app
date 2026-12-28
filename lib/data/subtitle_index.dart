import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import 'local_documents.dart';

class SubtitleCue {
  final Duration start;
  final String text;
  const SubtitleCue(this.start, this.text);
}

class SubtitleIndex {
  static Duration? _time(String raw) {
    final parts = raw.replaceAll(',', '.').split(':');
    if (parts.length != 2 && parts.length != 3) return null;
    final seconds = double.tryParse(parts.last);
    final minutes = int.tryParse(parts[parts.length - 2]);
    final hours = parts.length == 3 ? int.tryParse(parts.first) : 0;
    if (seconds == null || minutes == null || hours == null || seconds < 0 || minutes < 0 || hours < 0) return null;
    return Duration(milliseconds: ((hours * 3600 + minutes * 60 + seconds) * 1000).round());
  }
  static List<SubtitleCue> parse(String source) {
    final cues = <SubtitleCue>[];
    for (final block in source.replaceAll('\r', '').split(RegExp(r'\n\s*\n'))) {
      final lines = block.split('\n');
      final i = lines.indexWhere((s) => s.contains('-->'));
      if (i < 0) continue;
      final start = _time(lines[i].split('-->').first.trim());
      final text = lines.skip(i + 1).join(' ').replaceAll(RegExp(r'<[^>]*>'), '').trim();
      if (start != null && text.isNotEmpty) cues.add(SubtitleCue(start, text));
    }
    return cues;
  }
  static Future<File> _file(String id) async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/subtitle_${sha256.convert(utf8.encode(id))}.txt');
  }
  static Future<List<SubtitleCue>> load(String id) async {
    final file = await _file(id);
    return await file.exists() ? parse(await file.readAsString()) : [];
  }
  static Future<List<SubtitleCue>?> importFile(String id) async {
    final bytes = await LocalDocuments.open('*/*');
    if (bytes == null) return null;
    if (bytes.length > 5 * 1024 * 1024) throw const FormatException('字幕文件超过 5 MB');
    final source = utf8.decode(bytes, allowMalformed: true).replaceFirst('\uFEFF', '');
    final cues = parse(source);
    if (cues.isEmpty) throw const FormatException('未找到 SRT 或 WebVTT 时间轴');
    await (await _file(id)).writeAsString(source, flush: true);
    return cues;
  }
}
