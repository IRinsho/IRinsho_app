import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PlaybackPreferences {
  static String _key(String scope) => 'playback_preferences_${sha256.convert(utf8.encode(scope))}';
  static Future<Map<String, dynamic>> load(String scope) async {
    final prefs = await SharedPreferences.getInstance();
    try { return (jsonDecode(prefs.getString(_key(scope)) ?? '{}') as Map).cast<String, dynamic>(); }
    catch (_) { return {}; }
  }
  static Future<void> save(String scope, Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(scope), jsonEncode(data));
  }
}
