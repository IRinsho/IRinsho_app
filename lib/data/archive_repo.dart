import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'archive_models.dart';

class ArchiveRepo {
  static const _cacheKey = 'irinsho_archive_json_v1';

  Future<ArchiveData> loadLocal() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_cacheKey);
    if (cached != null && cached.isNotEmpty) {
      try {
        return ArchiveData.fromJson(jsonDecode(cached) as Map<String, dynamic>);
      } catch (_) {
        // 缓存损坏时回退到内置快照
      }
    }
    final raw = await rootBundle.loadString('assets/archive.json');
    return ArchiveData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<ArchiveData> syncRemote() async {
    final local = await loadLocal();
    final url = local.site.resolveUrl('data/archive.json');
    if (url.isEmpty) {
      throw Exception('未配置远程档案地址');
    }
    final res = await http
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) {
      throw Exception('同步失败 (HTTP ${res.statusCode})');
    }
    final body = utf8.decode(res.bodyBytes);
    final decoded = jsonDecode(body) as Map<String, dynamic>;
    final data = ArchiveData.fromJson(decoded);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cacheKey, body);
    return data;
  }
}
