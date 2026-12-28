import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WatchPreferences {
  static const _channel = MethodChannel('lumiark/reminders');
  static Future<Map<String, dynamic>> load() async {
    final prefs = await SharedPreferences.getInstance();
    try { return (jsonDecode(prefs.getString('watch_preferences') ?? '{}') as Map).cast<String, dynamic>(); }
    catch (_) { return {}; }
  }
  static Future<void> save(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('watch_preferences', jsonEncode(data));
  }
  static Future<bool> remind(int id, String title, int weekday, int hour, int minute, String zone) async =>
      await _channel.invokeMethod<bool>('schedule', {'id': id, 'title': title, 'weekday': weekday,
        'hour': hour, 'minute': minute, 'zone': zone}) ?? false;
  static Future<void> cancel(int id) async { await _channel.invokeMethod<void>('cancel', {'id': id}); }
}
