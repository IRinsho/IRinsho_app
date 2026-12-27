import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class TmdbService {
  static const _base = 'https://api.themoviedb.org/3';
  static const _imgBase = 'https://image.tmdb.org/t/p/w500';
  static const _cachePrefix = 'ir_tmdb_logo_v2_';

  static final Map<String, String> _memCache = {};

  static bool _isBearerToken(String key) {
    final trimmed = key.trim();
    return trimmed.startsWith('eyJ') || trimmed.length > 48;
  }

  static Uri _buildUri(String path, Map<String, String> params, String apiKey) {
    final qp = Map<String, String>.from(params);
    if (!_isBearerToken(apiKey)) {
      qp['api_key'] = apiKey.trim();
    }
    return Uri.parse('$_base$path').replace(queryParameters: qp);
  }

  static Map<String, String> _buildHeaders(String apiKey) {
    final headers = <String, String>{'Accept': 'application/json'};
    if (_isBearerToken(apiKey)) {
      headers['Authorization'] = 'Bearer ${apiKey.trim()}';
    }
    return headers;
  }

  static String _cacheKey(String query, bool isMovie) =>
      '$_cachePrefix${isMovie ? 'm' : 't'}_${query.trim().toLowerCase()}';

  static void clearMemoryCache() => _memCache.clear();

  /// 从 TMDB 获取作品透明 PNG Logo URL（优先 zh > ja > en > 无语言）
  /// 仅持久化成功的 URL，避免网络抖动或无 Key 时的空结果永久缓存。
  static Future<String?> fetchLogoUrl({
    required String apiKey,
    required String title,
    String? altTitle,
    bool preferMovie = false,
  }) async {
    final key = apiKey.trim();
    final q = title.trim();
    if (key.isEmpty || q.isEmpty) return null;

    final cKey = _cacheKey(q, preferMovie);
    if (_memCache.containsKey(cKey)) {
      final hit = _memCache[cKey]!;
      return hit.isEmpty ? null : hit;
    }

    final prefs = await SharedPreferences.getInstance();
    final diskHit = prefs.getString(cKey);
    if (diskHit != null && diskHit.isNotEmpty) {
      _memCache[cKey] = diskHit;
      return diskHit;
    }

    final attempts = <String>[q];
    if (altTitle != null && altTitle.trim().isNotEmpty && altTitle.trim() != q) {
      attempts.add(altTitle.trim());
    }

    final order = preferMovie ? ['movie', 'tv'] : ['tv', 'movie'];

    String? foundUrl;
    for (final term in attempts) {
      for (final mediaType in order) {
        foundUrl = await _searchAndPickLogo(apiKey: key, query: term, mediaType: mediaType);
        if (foundUrl != null) break;
      }
      if (foundUrl != null) break;
    }

    if (foundUrl != null && foundUrl.isNotEmpty) {
      _memCache[cKey] = foundUrl;
      await prefs.setString(cKey, foundUrl);
    } else {
      _memCache[cKey] = '';
    }
    return foundUrl;
  }

  static Future<String?> _searchAndPickLogo({
    required String apiKey,
    required String query,
    required String mediaType,
  }) async {
    try {
      Future<List<dynamic>> doSearch(Map<String, String> params) async {
        final searchUri = _buildUri('/search/$mediaType', params, apiKey);
        final searchResp = await http
            .get(searchUri, headers: _buildHeaders(apiKey))
            .timeout(const Duration(seconds: 8));
        if (searchResp.statusCode != 200) return const [];
        final searchJson = jsonDecode(searchResp.body) as Map<String, dynamic>;
        return searchJson['results'] as List<dynamic>? ?? const [];
      }

      var results = await doSearch({'query': query, 'language': 'zh-CN', 'page': '1'});
      if (results.isEmpty) {
        results = await doSearch({'query': query, 'page': '1'});
      }
      if (results.isEmpty) return null;

      final first = results.first as Map<String, dynamic>;
      final id = first['id'];
      if (id == null) return null;

      final imgUri = _buildUri(
        '/$mediaType/$id/images',
        {'include_image_language': 'zh,ja,en,null'},
        apiKey,
      );
      final imgResp = await http
          .get(imgUri, headers: _buildHeaders(apiKey))
          .timeout(const Duration(seconds: 8));
      if (imgResp.statusCode != 200) return null;

      final imgJson = jsonDecode(imgResp.body) as Map<String, dynamic>;
      final logos = (imgJson['logos'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .where((l) => (l['file_path'] as String?)?.isNotEmpty ?? false)
          .toList();
      if (logos.isEmpty) return null;

      int langRank(Map<String, dynamic> logo) {
        final lang = (logo['iso_639_1'] as String?)?.toLowerCase() ?? '';
        final country = (logo['iso_3166_1'] as String?)?.toUpperCase() ?? '';
        // 严格优先级：简体中文 (zh-CN) > 其他中文 (zh) > 日语 (ja) > 英语 (en) > 无语言
        if (lang == 'zh' && (country == 'CN' || country == 'SG' || country.isEmpty)) return 0;
        if (lang == 'zh') return 1;
        if (lang == 'ja') return 2;
        if (lang == 'en') return 3;
        if (lang.isEmpty) return 4;
        return 5;
      }

      logos.sort((a, b) {
        final la = langRank(a);
        final lb = langRank(b);
        if (la != lb) return la.compareTo(lb);
        final va = (a['vote_average'] as num?)?.toDouble() ?? 0;
        final vb = (b['vote_average'] as num?)?.toDouble() ?? 0;
        return vb.compareTo(va);
      });

      final filePath = logos.first['file_path'] as String;
      final normalized = filePath.endsWith('.svg')
          ? filePath.replaceFirst(RegExp(r'\.svg$'), '.png')
          : filePath;
      return '$_imgBase$normalized';
    } catch (_) {
      return null;
    }
  }
}
