import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

class EmbyAuthResult {
  final String serverUrl;
  final String userId;
  final String accessToken;

  const EmbyAuthResult({
    required this.serverUrl,
    required this.userId,
    required this.accessToken,
  });
}

class EmbyMediaItem {
  final String id;
  final String name;
  final String type; // Series, Movie, Episode
  final String overview;
  final int indexNumber;
  final int parentIndexNumber;
  final double communityRating;
  final bool hasPrimaryImage;
  final List<String> genres;

  const EmbyMediaItem({
    required this.id,
    required this.name,
    required this.type,
    required this.overview,
    required this.indexNumber,
    required this.parentIndexNumber,
    required this.communityRating,
    required this.hasPrimaryImage,
    this.genres = const [],
  });

  bool get isSeries => type == 'Series';

  factory EmbyMediaItem.fromJson(Map<String, dynamic> json) {
    final tags = (json['ImageTags'] as Map?)?.cast<String, dynamic>() ?? const {};
    final genres = (json['Genres'] as List? ?? const [])
        .map((e) => e.toString())
        .toList();
    return EmbyMediaItem(
      id: json['Id'] as String? ?? '',
      name: json['Name'] as String? ?? '未命名',
      type: json['Type'] as String? ?? '',
      overview: json['Overview'] as String? ?? '',
      indexNumber: (json['IndexNumber'] as num?)?.toInt() ?? 0,
      parentIndexNumber: (json['ParentIndexNumber'] as num?)?.toInt() ?? 1,
      communityRating: (json['CommunityRating'] as num?)?.toDouble() ?? 0.0,
      hasPrimaryImage: tags.containsKey('Primary'),
      genres: genres,
    );
  }
}

class EmbyService {
  static const _animeKeywords = [
    '动漫',
    '动画',
    '番剧',
    '二次元',
    '新番',
    '里番',
    'anime',
    'animation',
    'bangumi',
  ];

  static bool _matchesAnimeKeyword(String text) {
    final low = text.toLowerCase();
    return _animeKeywords.any((kw) => low.contains(kw));
  }

  static String normalizeServer(String url) {
    var clean = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (clean.isNotEmpty && !clean.startsWith('http://') && !clean.startsWith('https://')) {
      clean = 'https://$clean';
    }
    return clean;
  }

  static Map<String, String> _headers(String token) => {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'X-Emby-Client': 'IRinshoApp',
        'X-Emby-Device-Name': 'Android',
        'X-Emby-Device-Id': 'irinsho-flutter-client',
        'X-Emby-Client-Version': '0.3.3',
        if (token.isNotEmpty) 'X-Emby-Token': token,
      };

  static Future<EmbyAuthResult> authenticate({
    required String serverUrl,
    required String username,
    required String password,
  }) async {
    final base = normalizeServer(serverUrl);
    final uri = Uri.parse('$base/Users/AuthenticateByName');
    try {
      final res = await http
          .post(
            uri,
            headers: _headers(''),
            body: jsonEncode({'Username': username.trim(), 'Pw': password}),
          )
          .timeout(const Duration(seconds: 12));

      if (res.statusCode == 401 || res.statusCode == 403) {
        throw Exception('Emby 用户名或密码不正确');
      }
      if (res.statusCode != 200) {
        throw Exception('Emby 登录失败（HTTP ${res.statusCode}）');
      }
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final user = (json['User'] as Map?)?.cast<String, dynamic>() ?? const {};
      final token = json['AccessToken'] as String? ?? '';
      final userId = user['Id'] as String? ?? '';
      if (token.isEmpty || userId.isEmpty) {
        throw Exception('Emby 返回的认证信息不完整');
      }
      return EmbyAuthResult(serverUrl: base, userId: userId, accessToken: token);
    } on TimeoutException {
      throw Exception('连接 Emby 服务器超时');
    } on SocketException {
      throw Exception('无法连接到 Emby 服务器，请检查地址与网络');
    }
  }

  /// 尝试识别 Emby 中的动漫/动画媒体库 ID（支持按库名自动过滤）
  static Future<List<String>> _findAnimeViewIds({
    required String base,
    required String apiKey,
    required String userId,
  }) async {
    if (userId.isEmpty) return const [];
    try {
      final uri = Uri.parse('$base/Users/$userId/Views');
      final res = await http
          .get(uri, headers: _headers(apiKey))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return const [];
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final items = (json['Items'] as List? ?? const []).whereType<Map>();
      final ids = <String>[];
      for (final item in items) {
        final name = (item['Name'] ?? '').toString();
        final id = (item['Id'] ?? '').toString();
        if (id.isNotEmpty && _matchesAnimeKeyword(name)) {
          ids.add(id);
        }
      }
      return ids;
    } catch (_) {
      return const [];
    }
  }

  static Future<List<EmbyMediaItem>> fetchLibrary({
    required String serverUrl,
    required String apiKey,
    required String userId,
    bool animeOnly = true,
    String searchTerm = '',
  }) async {
    final base = normalizeServer(serverUrl);
    final userPath = userId.isNotEmpty ? '/Users/$userId/Items' : '/Items';

    List<String> animeParentIds = const [];
    if (animeOnly) {
      animeParentIds = await _findAnimeViewIds(base: base, apiKey: apiKey, userId: userId);
    }

    final query = <String, String>{
      'IncludeItemTypes': 'Series,Movie',
      'Recursive': 'true',
      'Fields': 'Overview,CommunityRating,Genres',
      'SortBy': 'DateLastContentAdded,SortName',
      'SortOrder': 'Descending',
      'Limit': '60',
    };
    if (searchTerm.trim().isNotEmpty) {
      query['SearchTerm'] = searchTerm.trim();
    }
    if (animeOnly && animeParentIds.isNotEmpty) {
      query['ParentId'] = animeParentIds.first;
    }

    final uri = Uri.parse('$base$userPath').replace(queryParameters: query);
    try {
      final res = await http
          .get(uri, headers: _headers(apiKey))
          .timeout(const Duration(seconds: 14));
      if (res.statusCode == 401) {
        throw Exception('Emby 凭据已失效，请重新连接');
      }
      if (res.statusCode != 200) {
        throw Exception('获取媒体库失败（HTTP ${res.statusCode}）');
      }
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      var items = (json['Items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => EmbyMediaItem.fromJson(e.cast<String, dynamic>()))
          .toList();

      // 若没有独立命名为“动漫/动画/番剧”的媒体库，则按 Genres 标签二次过滤
      if (animeOnly && animeParentIds.isEmpty) {
        final filtered = items
            .where((item) => item.genres.any((g) => _matchesAnimeKeyword(g)))
            .toList();
        if (filtered.isNotEmpty) {
          items = filtered;
        }
      }
      return items;
    } on TimeoutException {
      throw Exception('获取 Emby 媒体库超时');
    } on SocketException {
      throw Exception('无法连接 Emby 服务器');
    }
  }

  static Future<List<EmbyMediaItem>> fetchEpisodes({
    required String serverUrl,
    required String apiKey,
    required String userId,
    required String seriesId,
  }) async {
    final base = normalizeServer(serverUrl);
    final userQuery = userId.isNotEmpty ? 'UserId=$userId&' : '';
    final uri = Uri.parse(
      '$base/Shows/$seriesId/Episodes?${userQuery}Fields=Overview',
    );
    final res = await http
        .get(uri, headers: _headers(apiKey))
        .timeout(const Duration(seconds: 14));
    if (res.statusCode != 200) {
      throw Exception('获取分集失败（HTTP ${res.statusCode}）');
    }
    final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    return (json['Items'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => EmbyMediaItem.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  static String imageUrl(String serverUrl, String itemId) {
    final base = normalizeServer(serverUrl);
    return '$base/Items/$itemId/Images/Primary?maxWidth=480&quality=88';
  }

  /// 直链在线流式播放（不下载到本地，供 media_kit / libmpv 直接播放）
  static String streamUrl({
    required String serverUrl,
    required String apiKey,
    required String itemId,
  }) {
    final base = normalizeServer(serverUrl);
    return '$base/Videos/$itemId/stream?static=true&api_key=${Uri.encodeQueryComponent(apiKey)}';
  }
}
