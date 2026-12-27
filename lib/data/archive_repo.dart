import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

  Future<ArchiveData> syncRemote({String customUrl = ''}) async {
    final local = await loadLocal();
    final override = customUrl.trim();
    final url = override.isNotEmpty
        ? override
        : local.site.resolveUrl('data/archive.json');
    if (url.isEmpty) {
      throw Exception('未配置同步地址，请前往「我的 → 设置」填写');
    }

    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) {
      throw Exception('同步地址格式不正确：$url');
    }

    try {
      final res = await http.get(uri).timeout(const Duration(seconds: 15));
      if (res.statusCode == 404) {
        throw Exception(
          '远程返回 404：网页仓库可能还没提交并推送 public/data/archive.json',
        );
      }
      if (res.statusCode != 200) {
        throw Exception('同步失败（HTTP ${res.statusCode}）');
      }
      final body = utf8.decode(res.bodyBytes);
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final data = ArchiveData.fromJson(decoded);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, body);
      return data;
    } on TimeoutException {
      throw Exception('连接超时，请检查网络或稍后重试');
    } on SocketException {
      throw Exception('无法连接服务器，请检查手机网络状态');
    } on FormatException {
      throw Exception('返回的数据不是有效的 JSON 格式');
    }
  }

  Future<void> clearCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_cacheKey);
  }
}
