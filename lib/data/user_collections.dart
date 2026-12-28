import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

class UserCollection {
  final String id, name;
  final Map<String, String> items;
  const UserCollection(this.id, this.name, this.items);
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'items': items};
  factory UserCollection.fromJson(Map<String, dynamic> json) => UserCollection(
    json['id'] as String, json['name'] as String,
    (json['items'] as Map? ?? const {}).map((k, v) => MapEntry(k.toString(), v.toString())));
}

abstract final class UserCollections {
  static String _key(String server, String user) =>
    'lumiark_collections_${sha256.convert(utf8.encode('$server|$user'))}';
  static Future<List<UserCollection>> load(String server, String user) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(server, user));
    if (raw == null) return [];
    final data = jsonDecode(raw) as List;
    return [for (final e in data.whereType<Map>()) UserCollection.fromJson(e.cast<String, dynamic>())];
  }
  static Future<void> save(String server, String user, List<UserCollection> collections) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(_key(server, user), jsonEncode(collections.map((c) => c.toJson()).toList()))) {
      throw StateError('保存片单失败');
    }
  }
  static UserCollection create(String name) =>
    UserCollection(DateTime.now().microsecondsSinceEpoch.toString(), name.trim(), {});

  static Future<void> add(String server, String user, String collectionId, String itemId, String title) async {
    final collections = await load(server, user);
    final i = collections.indexWhere((c) => c.id == collectionId);
    if (i < 0) throw StateError('片单不存在');
    final c = collections[i];
    collections[i] = UserCollection(c.id, c.name, {...c.items, itemId: title});
    await save(server, user, collections);
  }
}
