import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';

class BangumiAnime {
  final int id;
  final String name;
  final String nameCn;
  final String summary;
  final String imageUrl;
  final String airDate;
  final double score;

  const BangumiAnime({
    required this.id,
    required this.name,
    required this.nameCn,
    required this.summary,
    required this.imageUrl,
    required this.airDate,
    required this.score,
  });

  String get displayName => nameCn.isNotEmpty ? nameCn : name;

  static String _httpsUrl(String raw) {
    final v = raw.trim();
    if (v.startsWith('http://')) {
      return 'https://${v.substring(7)}';
    }
    return v;
  }

  factory BangumiAnime.fromJson(Map<String, dynamic> json) {
    final images = (json['images'] as Map?)?.cast<String, dynamic>() ?? const {};
    final rating = (json['rating'] as Map?)?.cast<String, dynamic>() ?? const {};
    final rawImg = (images['large'] as String?) ??
        (images['common'] as String?) ??
        (images['medium'] as String?) ??
        (json['image'] as String?) ??
        '';
    return BangumiAnime(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
      nameCn: json['name_cn'] as String? ?? '',
      summary: json['summary'] as String? ?? '',
      imageUrl: _httpsUrl(rawImg),
      airDate: (json['air_date'] as String?) ?? (json['date'] as String?) ?? '',
      score: (rating['score'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class BangumiDay {
  final int weekdayId; // 1..7 (周一..周日)
  final String label;
  final List<BangumiAnime> items;

  const BangumiDay({
    required this.weekdayId,
    required this.label,
    required this.items,
  });
}

class BangumiService {
  static const _kProgress = 'ir_bgm_watched_ep_v1';
  static const _kCalendarCache = 'ir_bgm_calendar_cache_v1';
  static const _headers = {
    'User-Agent': 'IRinsho/IRinsho_app (https://github.com/IRinsho/IRinsho_app)',
    'Accept': 'application/json',
  };

  static Future<List<({BangumiAnime anime, String relation})>> relations(int id) async {
    final res = await http.get(Uri.https('api.bgm.tv', '/v0/subjects/$id/subjects'), headers: _headers)
        .timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) throw Exception('Bangumi 请求失败（HTTP ${res.statusCode}）');
    final list = jsonDecode(utf8.decode(res.bodyBytes)) as List;
    return [for (final raw in list.whereType<Map>())
      (anime: BangumiAnime.fromJson(raw.cast<String, dynamic>()), relation: raw['relation'] as String? ?? '关联')];
  }

  static Future<List<BangumiDay>> fetchCalendar() async {
    final uri = Uri.https('api.bgm.tv', '/calendar');
    try {
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 12));

      if (res.statusCode != 200) {
        return _loadCachedOrThrow('Bangumi 请求失败（HTTP ${res.statusCode}）');
      }
      final body = utf8.decode(res.bodyBytes);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kCalendarCache, body);
      return _parseCalendar(body);
    } on TimeoutException {
      return _loadCachedOrThrow('连接 Bangumi 超时，请检查网络或重试');
    } on SocketException {
      return _loadCachedOrThrow('网络不可用，无法获取每日放送表');
    } catch (e) {
      return _loadCachedOrThrow('Bangumi 数据解析失败：$e');
    }
  }

  /// 搜索 Bangumi 动画条目（优先 v0 POST 接口，失败或无结果自动回退旧版 GET 搜索接口）
  static Future<List<BangumiAnime>> searchSubjects(String keyword, {http.Client? client}) async {
    final q = keyword.trim();
    if (q.isEmpty) return const [];

    try {
      final v0Uri = Uri.https('api.bgm.tv', '/v0/search/subjects', {'limit': '24'});
      final res = await ApiClient
          .post(
            v0Uri,
            client: client,
            headers: {
              ..._headers,
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'keyword': q,
              'sort': 'match',
              'filter': {
                'type': [2],
              },
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final data = json['data'] as List<dynamic>? ?? const [];
        final hits = data
            .whereType<Map>()
            .map((e) => BangumiAnime.fromJson(e.cast<String, dynamic>()))
            .toList();
        if (hits.isNotEmpty) return hits;
      }
    } on ApiFailure {
      if (client != null) rethrow;
    } catch (_) {
      // 自动回退到兼容 GET 接口
    }

    final legacyUri = Uri.https(
      'api.bgm.tv',
      '/search/subject/${Uri.encodeComponent(q)}',
      {'type': '2', 'responseGroup': 'large', 'max_results': '24'},
    );
    try {
      final res = await ApiClient.get(legacyUri, headers: _headers, client: client);
      if (res.statusCode != 200) {
        throw Exception('Bangumi 搜索失败（HTTP ${res.statusCode}）');
      }
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final list = json['list'] as List<dynamic>? ?? const [];
      return list
          .whereType<Map>()
          .map((e) => BangumiAnime.fromJson(e.cast<String, dynamic>()))
          .toList();
    } on TimeoutException {
      throw Exception('搜索 Bangumi 超时，请稍后重试');
    } on SocketException {
      throw Exception('网络不可用，无法搜索 Bangumi');
    }
  }

  static Future<List<BangumiDay>> _loadCachedOrThrow(String message) async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_kCalendarCache);
    if (cached != null && cached.isNotEmpty) {
      return _parseCalendar(cached);
    }
    throw Exception(message);
  }

  static List<BangumiDay> _parseCalendar(String raw) {
    final list = jsonDecode(raw) as List;
    return list.map((entry) {
      final map = (entry as Map).cast<String, dynamic>();
      final weekday = (map['weekday'] as Map?)?.cast<String, dynamic>() ?? const {};
      final id = (weekday['id'] as num?)?.toInt() ?? 1;
      final cn = weekday['cn'] as String? ?? '星期$id';
      final items = (map['items'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => BangumiAnime.fromJson(item.cast<String, dynamic>()))
          .toList();
      return BangumiDay(weekdayId: id, label: cn, items: items);
    }).toList();
  }

  static Future<Map<int, int>> loadWatchedMap() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kProgress);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(int.parse(k), (v as num).toInt()));
    } catch (_) {
      return {};
    }
  }

  static Future<void> setWatchedEpisode(int subjectId, int episode) async {
    final prefs = await SharedPreferences.getInstance();
    final map = await loadWatchedMap();
    if (episode <= 0) {
      map.remove(subjectId);
    } else {
      map[subjectId] = episode;
    }
    final encoded = jsonEncode(map.map((k, v) => MapEntry(k.toString(), v)));
    await prefs.setString(_kProgress, encoded);
  }
}
