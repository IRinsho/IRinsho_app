import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'home_layout.dart';
import 'local_documents.dart';
import 'viewing_store.dart';
import 'user_collections.dart';
import 'watch_plan.dart';

class ViewingBackup {
  static Future<bool> export({bool includeDirectUrls = false, String server = '', String user = ''}) async {
    final store = ViewingStore.instance;
    final entries = <Map<String, dynamic>>[];
    var imageBytes = 0;
    for (final e in store.entries) {
      final data = e.toJson()..remove('imagePath');
      if (!includeDirectUrls) data.remove('directUrl');
      if (e.imagePath.isNotEmpty) {
        final file = File(e.imagePath);
        if (await file.exists()) {
          final size = await file.length();
          if (imageBytes + size <= 60 * 1024 * 1024) {
            data['image'] = base64Encode(await file.readAsBytes());
            imageBytes += size;
          }
        }
      }
      entries.add(data);
    }
    final bytes = utf8.encode(jsonEncode({'format': 'lumiark-backup', 'version': 1,
      'entries': entries, 'stats': store.stats.map((s) => s.toJson()).toList(),
      if (server.isNotEmpty) 'collections': (await UserCollections.load(server, user)).map((c) => c.toJson()).toList(),
      'watchPlan': await WatchPlan.load(),
      'layout': {'order': HomeLayout.instance.order, 'density': HomeLayout.instance.density}}));
    if (bytes.length > 100 * 1024 * 1024) throw StateError('备份超过 100 MB');
    return LocalDocuments.save(Uint8List.fromList(bytes), name: 'LumiArk-备份-${viewingDay(DateTime.now())}.json', mime: 'application/json');
  }

  static Map<String, dynamic> parse(Uint8List bytes) {
    final data = (jsonDecode(utf8.decode(bytes)) as Map).cast<String, dynamic>();
    if (data['format'] != 'lumiark-backup' || data['version'] != 1 ||
        data['entries'] is! List || data['stats'] is! List) throw const FormatException('备份格式不支持');
    if ((data['entries'] as List).length > 10000 || (data['stats'] as List).length > 100000) {
      throw const FormatException('备份记录过多');
    }
    return data;
  }

  static Future<void> restore(Map<String, dynamic> data, {required bool restoreLayout,
    String server = '', String user = ''}) async {
    final entries = <ViewingEntry>[];
    final stats = <ViewingStat>[];
    final existing = ViewingStore.instance.entries.map((e) => e.id).toSet();
    final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/viewing_frames');
    await dir.create(recursive: true);
    var index = 0;
    for (final raw in data['entries'] as List) {
      try {
        final map = (raw as Map).cast<String, dynamic>();
        final entry = ViewingEntry.fromJson({...map, 'imagePath': ''});
        if (!existing.add(entry.id)) continue;
        var path = '';
        final image = map['image'];
        if (image is String && image.length <= 12 * 1024 * 1024) {
          final bytes = base64Decode(image);
          if (bytes.isNotEmpty) {
            final file = File('${dir.path}/restore_${DateTime.now().microsecondsSinceEpoch}_${index++}.png');
            await file.writeAsBytes(bytes, flush: true);
            path = file.path;
          }
        }
        entries.add(ViewingEntry(id: entry.id, itemId: entry.itemId, title: entry.title, series: entry.series,
          kind: entry.kind, createdAt: entry.createdAt, positionMs: entry.positionMs, note: entry.note,
          rating: entry.rating, imagePath: path, directUrl: _safeUrl(entry.directUrl)));
      } on FormatException { continue; } on TypeError { continue; } on ArgumentError { continue; }
    }
    for (final raw in data['stats'] as List) {
      try {
        final stat = ViewingStat.fromJson((raw as Map).cast<String, dynamic>());
        if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(stat.day) && stat.seconds >= 0) stats.add(stat);
      }
      on FormatException { continue; } on TypeError { continue; }
    }
    await ViewingStore.instance.merge(entries, stats);
    if (server.isNotEmpty && data['collections'] is List) {
      final collections = await UserCollections.load(server, user);
      final ids = collections.map((c) => c.id).toSet();
      for (final raw in (data['collections'] as List).whereType<Map>()) {
        try {
          final collection = UserCollection.fromJson(raw.cast<String, dynamic>());
          if (ids.add(collection.id)) collections.add(collection);
        } on TypeError { continue; }
      }
      await UserCollections.save(server, user, collections);
    }
    if (data['watchPlan'] is List) {
      final plan = await WatchPlan.load();
      final ids = plan.map((e) => e['id']).toSet();
      for (final raw in (data['watchPlan'] as List).whereType<Map>()) {
        if (raw['id'] is String && ids.add(raw['id'])) plan.add(raw.cast<String, dynamic>());
      }
      await WatchPlan.save(plan);
    }
    final layout = data['layout'];
    if (restoreLayout && layout is Map) {
      final saved = (layout['order'] as List? ?? []).whereType<String>().where(HomeLayout.defaults.contains).toSet();
      final order = [...saved, ...HomeLayout.defaults.where((e) => !saved.contains(e))];
      await HomeLayout.instance.update(order, ((layout['density'] as num?)?.toInt() ?? 1).clamp(0, 2));
    }
  }

  static String _safeUrl(String raw) {
    final uri = Uri.tryParse(raw);
    return uri != null && (uri.scheme == 'https' || uri.scheme == 'http') && uri.host.isNotEmpty ? raw : '';
  }
}
