import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

String viewingDay(DateTime date) => '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class ViewingEntry {
  final String id, itemId, title, series, kind, note, imagePath, directUrl;
  final DateTime createdAt;
  final int positionMs, rating;
  const ViewingEntry({required this.id, required this.itemId, required this.title, required this.series,
    required this.kind, required this.createdAt, required this.positionMs, this.note = '', this.rating = 0,
    this.imagePath = '', this.directUrl = ''});

  Map<String, dynamic> toJson() => {'id': id, 'itemId': itemId, 'title': title, 'series': series,
    'kind': kind, 'createdAt': createdAt.toIso8601String(), 'positionMs': positionMs, 'note': note,
    'rating': rating, 'imagePath': imagePath, 'directUrl': directUrl};
  factory ViewingEntry.fromJson(Map<String, dynamic> j) => ViewingEntry(
    id: j['id'] as String, itemId: j['itemId'] as String, title: j['title'] as String,
    series: j['series'] as String? ?? '', kind: j['kind'] as String? ?? 'bookmark',
    createdAt: DateTime.parse(j['createdAt'] as String), positionMs: (j['positionMs'] as num?)?.toInt() ?? 0,
    note: j['note'] as String? ?? '', rating: (j['rating'] as num?)?.toInt() ?? 0,
    imagePath: j['imagePath'] as String? ?? '', directUrl: j['directUrl'] as String? ?? '',
  );
}

class ViewingStat {
  final String day, itemId, title, series;
  final int seconds;
  final List<String> genres;
  const ViewingStat(this.day, this.itemId, this.title, this.series, this.seconds, [this.genres = const []]);
  Map<String, dynamic> toJson() => {'day': day, 'itemId': itemId, 'title': title, 'series': series, 'seconds': seconds, 'genres': genres};
  factory ViewingStat.fromJson(Map<String, dynamic> j) => ViewingStat(j['day'] as String, j['itemId'] as String,
    j['title'] as String, j['series'] as String? ?? '', (j['seconds'] as num?)?.toInt() ?? 0,
    (j['genres'] as List? ?? const []).map((e) => e.toString()).toList());
}

/// Local-only viewing history. Writes are serialized to preserve rapid edits.
class ViewingStore extends ChangeNotifier {
  ViewingStore._();
  static final instance = ViewingStore._();
  final List<ViewingEntry> _entries = [];
  final Map<String, ViewingStat> _stats = {};
  Future<void> _writes = Future.value();
  List<ViewingEntry> get entries => List.unmodifiable(_entries);
  List<ViewingStat> get stats => List.unmodifiable(_stats.values);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final data = jsonDecode(prefs.getString('viewing_library_v1') ?? '{}') as Map<String, dynamic>;
      _entries..clear()..addAll((data['entries'] as List? ?? const []).map((e) => ViewingEntry.fromJson((e as Map).cast<String, dynamic>())));
      _stats.clear();
      for (final raw in data['stats'] as List? ?? const []) {
        final stat = ViewingStat.fromJson((raw as Map).cast<String, dynamic>());
        _stats['${stat.day}|${stat.itemId}'] = stat;
      }
    } catch (_) { _entries.clear(); _stats.clear(); }
    notifyListeners();
  }

  Future<void> _save() {
    final snapshot = jsonEncode({'entries': _entries.map((e) => e.toJson()).toList(),
      'stats': _stats.values.map((e) => e.toJson()).toList()});
    notifyListeners();
    final write = _writes.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setString('viewing_library_v1', snapshot)) throw StateError('保存失败');
    });
    _writes = write.catchError((Object _) {});
    return write;
  }

  Future<void> add(ViewingEntry entry) { _entries.insert(0, entry); return _save(); }
  Future<void> remove(String id) { _entries.removeWhere((e) => e.id == id); return _save(); }
  Future<void> reorderBookmarks(List<String> ids) {
    final order = {for (var i = 0; i < ids.length; i++) ids[i]: i};
    final bookmarks = _entries.where((e) => e.kind == 'bookmark').toList()
      ..sort((a, b) => (order[a.id] ?? ids.length).compareTo(order[b.id] ?? ids.length));
    _entries..removeWhere((e) => e.kind == 'bookmark')..addAll(bookmarks);
    return _save();
  }

  Future<void> merge(List<ViewingEntry> entries, List<ViewingStat> stats) {
    final existing = _entries.map((e) => e.id).toSet();
    _entries.insertAll(0, entries.where((e) => existing.add(e.id)));
    for (final stat in stats) {
      final key = '${stat.day}|${stat.itemId}';
      if ((_stats[key]?.seconds ?? -1) < stat.seconds) _stats[key] = stat;
    }
    return _save();
  }
  Future<void> record({required String itemId, required String title, required String series, required int seconds,
    List<String> genres = const [], DateTime? date}) {
    if (seconds <= 0) return Future.value();
    final day = viewingDay(date ?? DateTime.now());
    final key = '$day|$itemId';
    _stats[key] = ViewingStat(day, itemId, title, series, (_stats[key]?.seconds ?? 0) + seconds,
      genres.isEmpty ? _stats[key]?.genres ?? const [] : genres);
    return _save();
  }
}
