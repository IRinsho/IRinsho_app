import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class ContinuePreferences {
  static String _key(String server, String user) =>
    'hidden_continue_${sha256.convert(utf8.encode('$server|$user'))}';

  static Future<Set<String>> load(String server, String user) async =>
    ((await SharedPreferences.getInstance()).getStringList(_key(server, user)) ?? const []).toSet();

  static Future<void> save(String server, String user, Set<String> ids) async {
    await (await SharedPreferences.getInstance()).setStringList(_key(server, user), ids.toList());
  }
}
