import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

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

  factory BangumiAnime.fromJson(Map<String, dynamic> json) {
    final images = (json['images'] as Map?)?.cast<String, dynamic>() ?? const {};
    final rating = (json['rating'] as Map?)?.cast<String, dynamic>() ?? const {};
    return BangumiAnime(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
      nameCn: json['name_cn'] as String? ?? '',
      summary: json['summary'] as String? ?? '',
      imageUrl: (images['large'] as String?) ??
          (images['common'] as String?) ??
          (images['medium'] as String?) ??
          (json['image'] as String?) ??
          '',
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

  static Future<List<BangumiDay>> fetchCalendar() async {
    final uri = Uri.https('api.bgm.tv', '/calendar');
    try {
      final res = await http.get(
        uri,
        headers: const {
          'User-Agent': 'IRinshoApp/0.3.3 (personal archive)',
          'Accept': 'application/json',
        },
      ).timeout(const Duration(seconds: 12));

      if (res.statusCode != 200) {
        throw Exception('Bangumi 请求失败（HTTP ${res.statusCode}）');
      }
      final body = utf8.decode(res.bodyBytes);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kCalendarCache, body);
      return _parseCalendar(body);
    } on TimeoutException {
      return _loadCachedOrThrow('连接 Bangumi 超时，请稍后重试');
    } on SocketException {
      return _loadCachedOrThrow('网络不可用，无法获取每日放送表');
    }
  }

  /// 搜索 Bangumi 动画条目（type=2）
  static Future<List<BangumiAnime>> searchSubjects(String keyword) async {
    final q = keyword.trim();
    if (q.isEmpty) return const [];

    final uri = Uri.https('api.bgm.tv', '/v0/search/subjects', {'limit': '24'});
    try {
      final res = await http
          .post(
            uri,
            headers: const {
              'User-Agent': 'IRinshoApp/0.3.3 (personal archive)',
              'Accept': 'application/json',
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
          .timeout(const Duration(seconds: 12));

      if (res.statusCode != 200) {
        throw Exception('搜索失败（HTTP ${res.statusCode}）');
      }
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final data = json['data'] as List<dynamic>? ?? const [];
      return data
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
