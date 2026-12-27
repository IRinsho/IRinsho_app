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

  const EmbyMediaItem({
    required this.id,
    required this.name,
    required this.type,
    required this.overview,
    required this.indexNumber,
    required this.parentIndexNumber,
    required this.communityRating,
    required this.hasPrimaryImage,
  });

  bool get isSeries => type == 'Series';

  factory EmbyMediaItem.fromJson(Map<String, dynamic> json) {
    final tags = (json['ImageTags'] as Map?)?.cast<String, dynamic>() ?? const {};
    return EmbyMediaItem(
      id: json['Id'] as String? ?? '',
      name: json['Name'] as String? ?? '未命名',
      type: json['Type'] as String? ?? '',
      overview: json['Overview'] as String? ?? '',
      indexNumber: (json['IndexNumber'] as num?)?.toInt() ?? 0,
      parentIndexNumber: (json['ParentIndexNumber'] as num?)?.toInt() ?? 1,
      communityRating: (json['CommunityRating'] as num?)?.toDouble() ?? 0.0,
      hasPrimaryImage: tags.containsKey('Primary'),
    );
  }
}

class EmbyService {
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
        'X-Emby-Client-Version': '0.3.0',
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

  static Future<List<EmbyMediaItem>> fetchLibrary({
    required String serverUrl,
    required String apiKey,
    required String userId,
  }) async {
    final base = normalizeServer(serverUrl);
    final userPath = userId.isNotEmpty ? '/Users/$userId/Items' : '/Items';
    final uri = Uri.parse(
      '$base$userPath?IncludeItemTypes=Series,Movie&Recursive=true'
      '&Fields=Overview,CommunityRating'
      '&SortBy=DateLastContentAdded,SortName&SortOrder=Descending&Limit=48',
    );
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
      final items = (json['Items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => EmbyMediaItem.fromJson(e.cast<String, dynamic>()))
          .toList();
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
