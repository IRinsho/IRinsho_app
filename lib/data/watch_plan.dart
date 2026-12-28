import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'emby_service.dart';

class WatchPlan {
  static Future<List<Map<String, dynamic>>> load() async {
    final prefs = await SharedPreferences.getInstance();
    try { return (jsonDecode(prefs.getString('watch_plan') ?? '[]') as List).whereType<Map>()
      .map((e) => e.cast<String, dynamic>()).toList(); } catch (_) { return []; }
  }
  static Future<void> save(List<Map<String, dynamic>> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('watch_plan', jsonEncode(items));
  }
  static Future<bool> toggle(EmbyMediaItem item) async {
    final items = await load();
    final exists = items.any((e) => e['id'] == item.id);
    if (exists) { items.removeWhere((e) => e['id'] == item.id); }
    else { items.add({'id': item.id, 'title': item.displayTitle, 'minutes': item.runTimeTicks ~/ 600000000}); }
    await save(items);
    return !exists;
  }
}
