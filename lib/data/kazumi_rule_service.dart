import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// 兼容 Kazumi JSON 格式的用户自定义规则模型
/// 注意：应用本身不内置任何第三方站点地址，所有规则均由用户自行导入。
class KazumiRule {
  final String name;
  final String api;
  final String type;
  final String baseURL;
  final String searchURL;
  final String searchList;
  final String searchName;
  final String searchResult;
  final String chapterRoads;
  final String chapterResult;
  final String userAgent;
  final bool useWebview;
  final bool usePost;
  final bool multiSources;
  final Map<String, dynamic> raw;

  const KazumiRule({
    required this.name,
    required this.baseURL,
    required this.searchURL,
    this.api = '1',
    this.type = 'anime',
    this.searchList = '',
    this.searchName = '',
    this.searchResult = '',
    this.chapterRoads = '',
    this.chapterResult = '',
    this.userAgent = '',
    this.useWebview = false,
    this.usePost = false,
    this.multiSources = true,
    this.raw = const {},
  });

  String get host {
    final uri = Uri.tryParse(baseURL);
    if (uri != null && uri.host.isNotEmpty) return uri.host;
    return baseURL;
  }

  factory KazumiRule.fromJson(Map<String, dynamic> json) {
    final name = (json['name'] ?? json['title'] ?? '').toString().trim();
    final baseURL = (json['baseURL'] ?? json['baseUrl'] ?? '').toString().trim();
    final searchURL = (json['searchURL'] ?? json['searchUrl'] ?? '').toString().trim();
    if (name.isEmpty) {
      throw const FormatException('规则缺少 name 字段');
    }
    if (baseURL.isEmpty && searchURL.isEmpty) {
      throw FormatException('规则「$name」缺少 baseURL / searchURL');
    }
    return KazumiRule(
      name: name,
      api: (json['api'] ?? '1').toString(),
      type: (json['type'] ?? 'anime').toString(),
      baseURL: baseURL,
      searchURL: searchURL,
      searchList: (json['searchList'] ?? '').toString(),
      searchName: (json['searchName'] ?? '').toString(),
      searchResult: (json['searchResult'] ?? '').toString(),
      chapterRoads: (json['chapterRoads'] ?? '').toString(),
      chapterResult: (json['chapterResult'] ?? '').toString(),
      userAgent: (json['userAgent'] ?? '').toString(),
      useWebview: json['useWebview'] == true,
      usePost: json['usePost'] == true,
      multiSources: json['multiSources'] != false,
      raw: json,
    );
  }

  Map<String, dynamic> toJson() {
    if (raw.isNotEmpty) return raw;
    return {
      'name': name,
      'api': api,
      'type': type,
      'baseURL': baseURL,
      'searchURL': searchURL,
      'searchList': searchList,
      'searchName': searchName,
      'searchResult': searchResult,
      'chapterRoads': chapterRoads,
      'chapterResult': chapterResult,
      'userAgent': userAgent,
      'useWebview': useWebview,
      'usePost': usePost,
      'multiSources': multiSources,
    };
  }
}

class KazumiImportResult {
  final int added;
  final int updated;
  final int skipped;
  final List<KazumiRule> rules;

  const KazumiImportResult({
    required this.added,
    required this.updated,
    required this.skipped,
    required this.rules,
  });
}

class KazumiRuleService {
  static const _kRulesKey = 'ir_kazumi_rules_json_v1';

  static Future<List<KazumiRule>> loadRules() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kRulesKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => KazumiRule.fromJson(e.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> saveRules(List<KazumiRule> rules) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(rules.map((r) => r.toJson()).toList());
    await prefs.setString(_kRulesKey, encoded);
  }

  /// 支持导入单条规则对象 {...} 或规则数组 [...]
  static Future<KazumiImportResult> importFromJsonString(String rawText) async {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('JSON 内容为空');
    }
    final decoded = jsonDecode(trimmed);
    final List<dynamic> list;
    if (decoded is Map) {
      // 兼容 { "rules": [...] } 包裹格式
      final inner = decoded['rules'];
      if (inner is List) {
        list = inner;
      } else {
        list = [decoded];
      }
    } else if (decoded is List) {
      list = decoded;
    } else {
      throw const FormatException('JSON 顶层必须是对象或数组');
    }

    final existing = (await loadRules()).toList();
    final byName = <String, int>{
      for (int i = 0; i < existing.length; i++) existing[i].name.toLowerCase(): i,
    };

    int added = 0;
    int updated = 0;
    int skipped = 0;

    for (final entry in list) {
      if (entry is! Map) {
        skipped++;
        continue;
      }
      try {
        final rule = KazumiRule.fromJson(entry.cast<String, dynamic>());
        final key = rule.name.toLowerCase();
        if (byName.containsKey(key)) {
          existing[byName[key]!] = rule;
          updated++;
        } else {
          byName[key] = existing.length;
          existing.add(rule);
          added++;
        }
      } catch (_) {
        skipped++;
      }
    }

    if (added == 0 && updated == 0) {
      throw const FormatException('未解析到有效的 Kazumi 规则（需包含 name 及 baseURL/searchURL）');
    }

    await saveRules(existing);
    return KazumiImportResult(
      added: added,
      updated: updated,
      skipped: skipped,
      rules: existing,
    );
  }

  /// 从用户自行提供的 HTTP/HTTPS JSON 链接导入规则
  static Future<KazumiImportResult> importFromUrl(String url) async {
    final clean = url.trim();
    final uri = Uri.tryParse(clean);
    if (uri == null || (!uri.isScheme('https') && !uri.isScheme('http'))) {
      throw const FormatException('请输入有效的 http/https JSON 规则链接');
    }
    try {
      final res = await http
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) {
        throw Exception('拉取规则失败（HTTP ${res.statusCode}）');
      }
      return importFromJsonString(utf8.decode(res.bodyBytes));
    } on TimeoutException {
      throw Exception('拉取规则链接超时');
    } on SocketException {
      throw Exception('无法访问该规则链接，请检查网络');
    }
  }

  static Future<List<KazumiRule>> removeRule(String name) async {
    final existing = (await loadRules()).where((r) => r.name != name).toList();
    await saveRules(existing);
    return existing;
  }

  static Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kRulesKey);
  }
}
