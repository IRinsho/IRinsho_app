import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'local_documents.dart';

class SubtitleCue {
  final Duration start;
  final String text;
  const SubtitleCue(this.start, this.text);
}

class SubtitleIndex {
  static final _cache = <String, List<SubtitleCue>>{};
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
    final cached = _cache[id];
    if (cached != null) return cached;
    final file = await _file(id);
    final cues = await file.exists() ? parse(await file.readAsString()) : <SubtitleCue>[];
    if (_cache.length >= 32) _cache.remove(_cache.keys.first);
    _cache[id] = cues;
    return cues;
  }
  static Future<List<({String id, String title, SubtitleCue cue})>> searchAll(String query) async {
    if (query.trim().isEmpty) return [];
    final prefs = await SharedPreferences.getInstance();
    final index = prefs.getStringList('subtitle_index_items') ?? const [];
    final result = <({String id, String title, SubtitleCue cue})>[];
    for (final id in index) {
      final title = prefs.getString('subtitle_title_$id') ?? id;
      for (final cue in await load(id)) {
        if (cue.text.toLowerCase().contains(query.toLowerCase())) result.add((id: id, title: title, cue: cue));
        if (result.length >= 100) return result;
      }
    }
    return result;
  }
  static Future<List<SubtitleCue>?> importFile(String id, {String title = ''}) async {
    final bytes = await LocalDocuments.open('*/*');
    if (bytes == null) return null;
    if (bytes.length > 5 * 1024 * 1024) throw const FormatException('字幕文件超过 5 MB');
    final source = utf8.decode(bytes, allowMalformed: true).replaceFirst('\uFEFF', '');
    final cues = parse(source);
    if (cues.isEmpty) throw const FormatException('未找到 SRT 或 WebVTT 时间轴');
    await (await _file(id)).writeAsString(source, flush: true);
    _cache.remove(id);
    final prefs = await SharedPreferences.getInstance();
    final ids = (prefs.getStringList('subtitle_index_items') ?? const []).toSet()..add(id);
    await prefs.setStringList('subtitle_index_items', ids.toList());
    await prefs.setString('subtitle_title_$id', title.isEmpty ? id : title);
    return cues;
  }
}
