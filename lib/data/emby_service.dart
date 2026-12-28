import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'api_client.dart';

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

class EmbyView {
  final String id;
  final String name;
  final String collectionType;
  final bool hasPrimaryImage;

  const EmbyView({
    required this.id,
    required this.name,
    required this.collectionType,
    required this.hasPrimaryImage,
  });

  factory EmbyView.fromJson(Map<String, dynamic> json) {
    final tags = (json['ImageTags'] as Map?)?.cast<String, dynamic>() ?? const {};
    return EmbyView(
      id: json['Id'] as String? ?? '',
      name: json['Name'] as String? ?? '分类',
      collectionType: json['CollectionType'] as String? ?? '',
      hasPrimaryImage: tags.containsKey('Primary'),
    );
  }
}

class EmbyPerson {
  final String id;
  final String name;
  final String role;
  final String primaryImageTag;

  const EmbyPerson({
    required this.id,
    required this.name,
    required this.role,
    required this.primaryImageTag,
  });

  factory EmbyPerson.fromJson(Map<String, dynamic> json) {
    return EmbyPerson(
      id: json['Id'] as String? ?? '',
      name: json['Name'] as String? ?? '',
      role: (json['Role'] as String?) ?? (json['Type'] as String?) ?? '',
      primaryImageTag: json['PrimaryImageTag'] as String? ?? '',
    );
  }
}

class EmbyStreamInfo {
  final int index;
  final String type; // Video, Audio, Subtitle
  final String codec;
  final String language;
  final String displayTitle;
  final int width;
  final int height;
  final String bitDepth;
  final String videoRange;
  final double frameRate;
  final bool isDefault;
  final bool isExternal;

  const EmbyStreamInfo({
    required this.index,
    required this.type,
    required this.codec,
    required this.language,
    required this.displayTitle,
    this.width = 0,
    this.height = 0,
    this.bitDepth = '',
    this.videoRange = '',
    this.frameRate = 0,
    this.isDefault = false,
    this.isExternal = false,
  });

  factory EmbyStreamInfo.fromJson(Map<String, dynamic> json) {
    final bd = json['BitDepth'];
    return EmbyStreamInfo(
      index: (json['Index'] as num?)?.toInt() ?? 0,
      type: json['Type'] as String? ?? '',
      codec: (json['Codec'] as String? ?? '').toUpperCase(),
      language: (json['Language'] as String? ?? '').toUpperCase(),
      displayTitle: json['DisplayTitle'] as String? ?? '',
      width: (json['Width'] as num?)?.toInt() ?? 0,
      height: (json['Height'] as num?)?.toInt() ?? 0,
      bitDepth: bd != null ? '$bd bit' : '',
      videoRange: _videoRange(json),
      frameRate: ((json['RealFrameRate'] ?? json['AverageFrameRate']) as num?)?.toDouble() ?? 0,
      isDefault: json['IsDefault'] == true,
      isExternal: json['IsExternal'] == true,
    );
  }

  static String _videoRange(Map<String, dynamic> json) {
    final range = '${json['VideoRange'] ?? ''} ${json['VideoRangeType'] ?? ''} ${json['ColorTransfer'] ?? ''}'.toUpperCase();
    if (range.contains('DOVI') || range.contains('DOLBY VISION')) return 'Dolby Vision';
    if (range.contains('HLG') || range.contains('ARIB')) return 'HLG';
    if (range.contains('HDR10') || range.contains('2084') || range.contains('HDR')) return 'HDR';
    if (range.contains('SDR') || range.contains('BT709')) return 'SDR';
    return '';
  }
}

class EmbyMediaSource {
  final String id;
  final String container;
  final int bitrate;
  final int sizeBytes;
  final List<EmbyStreamInfo> streams;

  const EmbyMediaSource({
    required this.id,
    required this.container,
    required this.bitrate,
    required this.sizeBytes,
    required this.streams,
  });

  factory EmbyMediaSource.fromJson(Map<String, dynamic> json) {
    final rawStreams = (json['MediaStreams'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => EmbyStreamInfo.fromJson(e.cast<String, dynamic>()))
        .toList();
    return EmbyMediaSource(
      id: json['Id'] as String? ?? '',
      container: (json['Container'] as String? ?? '').toUpperCase(),
      bitrate: (json['Bitrate'] as num?)?.toInt() ?? 0,
      sizeBytes: (json['Size'] as num?)?.toInt() ?? 0,
      streams: rawStreams,
    );
  }

  List<String> get specBadges {
    final badges = <String>[];
    final video = streams.where((s) => s.type == 'Video').firstOrNull;
    final audio = streams.where((s) => s.type == 'Audio').firstOrNull;
    if (video != null) {
      if (video.height >= 2000) {
        badges.add('4K');
      } else if (video.height > 0) {
        badges.add('${video.height}p');
      }
      if (video.codec.isNotEmpty) badges.add(video.codec);
      if (video.videoRange.isNotEmpty) badges.add(video.videoRange);
    }
    if (container.isNotEmpty) badges.add(container);
    if (audio != null && audio.codec.isNotEmpty) badges.add(audio.codec);
    if (video != null && video.bitDepth.isNotEmpty) badges.add(video.bitDepth);
    if (bitrate > 0) {
      badges.add('${(bitrate / 1000000).toStringAsFixed(1)} Mbps');
    }
    if (video != null && video.frameRate > 0) {
      badges.add('${video.frameRate.toStringAsFixed(2)} fps');
    }
    if (sizeBytes > 0) {
      final gb = sizeBytes / (1024 * 1024 * 1024);
      if (gb >= 1.0) {
        badges.add('${gb.toStringAsFixed(1)} GB');
      } else {
        badges.add('${(sizeBytes / (1024 * 1024)).round()} MB');
      }
    }
    return badges;
  }
}

class EmbyMediaItem {
  final String id;
  final String name;
  final String seriesName;
  final String seriesId;
  final String type; // Series, Movie, Episode
  final String overview;
  final int indexNumber;
  final int parentIndexNumber;
  final int productionYear;
  final String status;
  final double communityRating;
  final bool hasPrimaryImage;
  final bool hasBackdrop;
  final String primaryImageTag;
  final String backdropImageTag;
  final bool hasLogo;
  final String parentLogoItemId;
  final bool isFavorite;
  final bool played;
  final int childCount;
  final int recursiveItemCount;
  final int playbackPositionTicks;
  final int runTimeTicks;
  final List<String> genres;
  final List<EmbyPerson> people;
  final List<EmbyMediaSource> mediaSources;

  const EmbyMediaItem({
    required this.id,
    required this.name,
    this.seriesName = '',
    this.seriesId = '',
    required this.type,
    required this.overview,
    required this.indexNumber,
    required this.parentIndexNumber,
    this.productionYear = 0,
    this.status = '',
    required this.communityRating,
    required this.hasPrimaryImage,
    this.hasBackdrop = false,
    this.primaryImageTag = '',
    this.backdropImageTag = '',
    this.hasLogo = false,
    this.parentLogoItemId = '',
    this.isFavorite = false,
    this.played = false,
    this.childCount = 0,
    this.recursiveItemCount = 0,
    this.playbackPositionTicks = 0,
    this.runTimeTicks = 0,
    this.genres = const [],
    this.people = const [],
    this.mediaSources = const [],
  });

  bool get isSeries => type == 'Series';
  bool get isEpisode => type == 'Episode';

  /// Emby 对 Series 的 ChildCount 是「季数」，RecursiveItemCount 才是真实「集数」
  int get episodeCount => isSeries ? recursiveItemCount : 0;

  String get displayTitle => isEpisode && seriesName.isNotEmpty ? seriesName : name;

  String get episodeCode =>
      indexNumber > 0 ? 'S${parentIndexNumber.toString().padLeft(2, '0')}E${indexNumber.toString().padLeft(2, '0')}' : '';

  double get progressFraction {
    if (runTimeTicks <= 0 || playbackPositionTicks <= 0) return 0;
    return (playbackPositionTicks / runTimeTicks).clamp(0.0, 1.0);
  }

  EmbyMediaSource? get primarySource => mediaSources.isNotEmpty ? mediaSources.first : null;

  factory EmbyMediaItem.fromJson(Map<String, dynamic> json) {
    final tags = (json['ImageTags'] as Map?)?.cast<String, dynamic>() ?? const {};
    final backdropTags = json['BackdropImageTags'] as List? ?? const [];
    final userData = (json['UserData'] as Map?)?.cast<String, dynamic>() ?? const {};
    final genres = (json['Genres'] as List? ?? const []).map((e) => e.toString()).toList();
    final people = (json['People'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => EmbyPerson.fromJson(e.cast<String, dynamic>()))
        .toList();
    final sources = (json['MediaSources'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => EmbyMediaSource.fromJson(e.cast<String, dynamic>()))
        .toList();

    return EmbyMediaItem(
      id: json['Id'] as String? ?? '',
      name: json['Name'] as String? ?? '未命名',
      seriesName: json['SeriesName'] as String? ?? '',
      seriesId: json['SeriesId'] as String? ?? '',
      type: json['Type'] as String? ?? '',
      overview: json['Overview'] as String? ?? '',
      indexNumber: (json['IndexNumber'] as num?)?.toInt() ?? 0,
      parentIndexNumber: (json['ParentIndexNumber'] as num?)?.toInt() ?? -1,
      productionYear: (json['ProductionYear'] as num?)?.toInt() ?? 0,
      status: json['Status'] as String? ?? '',
      communityRating: (json['CommunityRating'] as num?)?.toDouble() ?? 0.0,
      hasPrimaryImage: tags.containsKey('Primary'),
      hasBackdrop: backdropTags.isNotEmpty,
      primaryImageTag: tags['Primary'] as String? ?? '',
      backdropImageTag: backdropTags.isNotEmpty ? backdropTags.first.toString() : '',
      hasLogo: tags.containsKey('Logo') || (json['ParentLogoImageTag'] as String? ?? '').isNotEmpty,
      parentLogoItemId: (json['ParentLogoItemId'] as String? ?? '').isNotEmpty
          ? json['ParentLogoItemId'] as String
          : (json['SeriesId'] as String? ?? ''),
      isFavorite: userData['IsFavorite'] == true,
      played: userData['Played'] == true,
      childCount: (json['ChildCount'] as num?)?.toInt() ?? 0,
      recursiveItemCount: (json['RecursiveItemCount'] as num?)?.toInt() ?? 0,
      playbackPositionTicks: (userData['PlaybackPositionTicks'] as num?)?.toInt() ?? 0,
      runTimeTicks: (json['RunTimeTicks'] as num?)?.toInt() ?? 0,
      genres: genres,
      people: people,
      mediaSources: sources,
    );
  }
}

class EmbyService {
  static Future<List<EmbyPerson>> searchPeople({required String serverUrl, required String apiKey,
    required String userId, required String query, http.Client? client}) async {
    final uri = Uri.parse('${normalizeServer(serverUrl)}/Persons').replace(queryParameters: {
      'SearchTerm': query, 'Limit': '30', if (userId.isNotEmpty) 'UserId': userId,
    });
    final res = await ApiClient.get(uri, headers: _headers(apiKey), client: client);
    if (res.statusCode != 200) throw Exception('人物搜索失败');
    final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map;
    return [for (final p in (data['Items'] as List? ?? []).whereType<Map>()) EmbyPerson.fromJson(p.cast<String, dynamic>())];
  }

  static Future<List<EmbyMediaItem>> personCredits({required String serverUrl, required String apiKey,
    required String userId, required String personId}) async {
    final uri = Uri.parse('${normalizeServer(serverUrl)}/Persons/${Uri.encodeComponent(personId)}/Credits')
      .replace(queryParameters: {if (userId.isNotEmpty) 'UserId': userId, 'Fields': 'Overview,Genres,MediaSources'});
    final res = await ApiClient.get(uri, headers: _headers(apiKey)).timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) throw Exception('获取作品失败');
    final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map;
    return [for (final p in (data['Items'] as List? ?? []).whereType<Map>()) EmbyMediaItem.fromJson(p.cast<String, dynamic>())];
  }
  static const _animeKeywords = [
    '动漫',
    '动画',
    '番剧',
    '二次元',
    '新番',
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
        'X-Emby-Client-Version': '0.4.0',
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
      final res = await ApiClient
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

  /// 测速并返回服务器响应延迟（ms），失败返回 -1
  static Future<int> pingServer(String serverUrl, String apiKey) async {
    final base = normalizeServer(serverUrl);
    if (base.isEmpty) return -1;
    final sw = Stopwatch()..start();
    try {
      final res = await ApiClient
          .get(Uri.parse('$base/System/Ping'), headers: _headers(apiKey))
          .timeout(const Duration(seconds: 6));
      sw.stop();
      return res.statusCode == 200 ? sw.elapsedMilliseconds : -1;
    } catch (_) {
      return -1;
    }
  }

  /// 读取服务器媒体库合集 / 分类视图
  static Future<List<EmbyView>> fetchViews({
    required String serverUrl,
    required String apiKey,
    required String userId,
  }) async {
    if (userId.isEmpty) return const [];
    final base = normalizeServer(serverUrl);
    final res = await ApiClient
        .get(Uri.parse('$base/Users/$userId/Views'), headers: _headers(apiKey))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return const [];
    final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    return (json['Items'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => EmbyView.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  /// 读取服务器端「继续播放」列表
  static Future<List<EmbyMediaItem>> fetchResumeItems({
    required String serverUrl,
    required String apiKey,
    required String userId,
    int limit = 16,
  }) async {
    if (userId.isEmpty) return const [];
    final base = normalizeServer(serverUrl);
    final uri = Uri.parse(
      '$base/Users/$userId/Items/Resume?Recursive=true&Limit=$limit'
      '&Fields=Overview,CommunityRating,Genres,MediaSources',
    );
    final res = await ApiClient.get(uri, headers: _headers(apiKey));
    if (res.statusCode != 200) throw Exception('获取继续播放失败');
    final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    return (json['Items'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => EmbyMediaItem.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  static Future<List<EmbyMediaItem>> fetchNextUp({required String serverUrl, required String apiKey,
    required String userId}) async {
    if (userId.isEmpty) return const [];
    final uri = Uri.parse('${normalizeServer(serverUrl)}/Shows/NextUp').replace(queryParameters: {
      'UserId': userId, 'Limit': '16', 'Fields': 'Overview,Genres,MediaSources',
    });
    final res = await ApiClient.get(uri, headers: _headers(apiKey));
    if (res.statusCode != 200) throw Exception('获取下一集失败');
    final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map;
    return (data['Items'] as List? ?? const []).whereType<Map>()
      .map((e) => EmbyMediaItem.fromJson(e.cast<String, dynamic>())).toList();
  }

  static Future<void> markPlayed({required String serverUrl, required String apiKey,
    required String userId, required String itemId}) async {
    if (userId.isEmpty) throw Exception('请先配置 Emby 用户');
    final uri = Uri.parse('${normalizeServer(serverUrl)}/Users/${Uri.encodeComponent(userId)}/PlayedItems/${Uri.encodeComponent(itemId)}');
    final res = await ApiClient.post(uri, headers: _headers(apiKey));
    if (res.statusCode < 200 || res.statusCode >= 300) throw Exception('标记已看失败');
  }

  /// 读取收藏列表
  static Future<List<EmbyMediaItem>> fetchFavorites({
    required String serverUrl,
    required String apiKey,
    required String userId,
  }) async {
    if (userId.isEmpty) return const [];
    final base = normalizeServer(serverUrl);
    final uri = Uri.parse(
      '$base/Users/$userId/Items?Filters=IsFavorite&Recursive=true'
      '&IncludeItemTypes=Series,Movie'
      '&Fields=Overview,CommunityRating,Genres,ProductionYear,ChildCount,RecursiveItemCount',
    );
    final res = await ApiClient.get(uri, headers: _headers(apiKey)).timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) return const [];
    final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    return (json['Items'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => EmbyMediaItem.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  static Future<void> setFavorite({
    required String serverUrl,
    required String apiKey,
    required String userId,
    required String itemId,
    required bool favorite,
  }) async {
    if (userId.isEmpty) return;
    final base = normalizeServer(serverUrl);
    final uri = Uri.parse('$base/Users/$userId/FavoriteItems/$itemId');
    if (favorite) {
      await ApiClient.post(uri, headers: _headers(apiKey)).timeout(const Duration(seconds: 8));
    } else {
      await ApiClient.delete(uri, headers: _headers(apiKey)).timeout(const Duration(seconds: 8));
    }
  }

  static Future<EmbyMediaItem?> fetchItemDetail({
    required String serverUrl,
    required String apiKey,
    required String userId,
    required String itemId,
  }) async {
    final base = normalizeServer(serverUrl);
    final path = userId.isNotEmpty ? '/Users/$userId/Items/$itemId' : '/Items/$itemId';
    final uri = Uri.parse(
      '$base$path?Fields=Overview,CommunityRating,Genres,People,MediaSources,Status,ChildCount,RecursiveItemCount',
    );
    try {
      final res = await ApiClient.get(uri, headers: _headers(apiKey)).timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return null;
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      return EmbyMediaItem.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  static Future<List<EmbyMediaItem>> fetchLibrary({
    required String serverUrl,
    required String apiKey,
    required String userId,
    bool animeOnly = true,
    String parentId = '',
    String searchTerm = '',
    http.Client? client,
  }) async {
    final base = normalizeServer(serverUrl);
    final userPath = userId.isNotEmpty ? '/Users/$userId/Items' : '/Items';
    final hasSearch = searchTerm.trim().isNotEmpty;

    List<String> animeParentIds = const [];
    // 搜索时跨全库检索，避免仅搜首个动画分类导致搜不到内容
    if (!hasSearch && animeOnly && parentId.isEmpty) {
      final views = await fetchViews(serverUrl: serverUrl, apiKey: apiKey, userId: userId);
      animeParentIds = views
          .where((v) => v.id.isNotEmpty && _matchesAnimeKeyword(v.name))
          .map((v) => v.id)
          .toList();
    }

    final query = <String, String>{
      'IncludeItemTypes': 'Series,Movie',
      'Recursive': 'true',
      'Fields': 'Overview,CommunityRating,Genres,ProductionYear,ChildCount,RecursiveItemCount,MediaSources',
      'SortBy': 'DateLastContentAdded,SortName',
      'SortOrder': 'Descending',
      'Limit': '60',
    };
    if (hasSearch) {
      query['SearchTerm'] = searchTerm.trim();
    }
    if (parentId.isNotEmpty) {
      query['ParentId'] = parentId;
    } else if (!hasSearch && animeOnly && animeParentIds.isNotEmpty) {
      query['ParentId'] = animeParentIds.first;
    }

    final uri = Uri.parse('$base$userPath').replace(queryParameters: query);
    try {
      final res = await ApiClient.get(uri, headers: _headers(apiKey), client: client,
        timeout: const Duration(seconds: 14));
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

      if (!hasSearch && parentId.isEmpty && animeOnly && animeParentIds.isEmpty) {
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
      '$base/Shows/$seriesId/Episodes?${userQuery}Fields=Overview,MediaSources,CommunityRating',
    );
    final res = await ApiClient.get(uri, headers: _headers(apiKey)).timeout(const Duration(seconds: 14));
    if (res.statusCode != 200) {
      throw Exception('获取分集失败（HTTP ${res.statusCode}）');
    }
    final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    return (json['Items'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => EmbyMediaItem.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  static String imageUrl(String serverUrl, String itemId, {String tag = ''}) {
    final base = normalizeServer(serverUrl);
    return '$base/Items/$itemId/Images/Primary?maxWidth=480&quality=88${tag.isEmpty ? '' : '&tag=${Uri.encodeQueryComponent(tag)}'}';
  }

  static String backdropImageUrl(String serverUrl, String itemId, {String tag = ''}) {
    final base = normalizeServer(serverUrl);
    return '$base/Items/$itemId/Images/Backdrop/0?maxWidth=1280&quality=88${tag.isEmpty ? '' : '&tag=${Uri.encodeQueryComponent(tag)}'}';
  }

  static String logoImageUrl(String serverUrl, String itemId) {
    final base = normalizeServer(serverUrl);
    return '$base/Items/$itemId/Images/Logo?maxWidth=640&quality=92';
  }

  static String? resolveLogoUrl(String serverUrl, EmbyMediaItem item) {
    if (normalizeServer(serverUrl).isEmpty) return null;
    final targetId = item.isEpisode && item.seriesId.isNotEmpty
        ? item.seriesId
        : (item.hasLogo ? item.id : (item.parentLogoItemId.isNotEmpty ? item.parentLogoItemId : item.id));
    return logoImageUrl(serverUrl, targetId);
  }

  static String personImageUrl(String serverUrl, String personId) {
    final base = normalizeServer(serverUrl);
    return '$base/Items/$personId/Images/Primary?maxWidth=240&quality=82';
  }

  static String streamUrl({
    required String serverUrl,
    required String apiKey,
    required String itemId,
  }) {
    final base = normalizeServer(serverUrl);
    return '$base/Videos/$itemId/stream?static=true&api_key=${Uri.encodeQueryComponent(apiKey)}';
  }

  /// 构建 Emby 字幕直链（兼容内封与外挂 ASS/SSA/SRT/VTT，用于播放器轨道回退加载）
  static String subtitleStreamUrl({
    required String serverUrl,
    required String apiKey,
    required String itemId,
    required String mediaSourceId,
    required int streamIndex,
    String codec = 'ass',
  }) {
    final base = normalizeServer(serverUrl);
    final rawExt = codec.trim().toLowerCase();
    final ext = switch (rawExt) {
      'subrip' || 'srt' => 'srt',
      'webvtt' || 'vtt' => 'vtt',
      'ssa' => 'ssa',
      _ => 'ass',
    };
    final srcId = mediaSourceId.isNotEmpty ? mediaSourceId : itemId;
    return '$base/Videos/$itemId/$srcId/Subtitles/$streamIndex/0/Stream.$ext'
        '?api_key=${Uri.encodeQueryComponent(apiKey)}';
  }

  /// 向 Emby 服务器实时上报播放进度（确保「继续播放」即时刷新）
  static Future<bool> reportPlaybackProgress({
    required String serverUrl,
    required String apiKey,
    required String itemId,
    required int positionTicks,
    required bool isPaused,
    bool stopped = false,
  }) async {
    final base = normalizeServer(serverUrl);
    if (base.isEmpty || apiKey.isEmpty || itemId.isEmpty) return false;
    final endpoint = stopped ? '/Sessions/Playing/Stopped' : '/Sessions/Playing/Progress';
    final uri = Uri.parse('$base$endpoint');
    try {
      final response = await ApiClient
          .post(
            uri,
            headers: _headers(apiKey),
            body: jsonEncode({
              'ItemId': itemId,
              'PositionTicks': positionTicks < 0 ? 0 : positionTicks,
              'IsPaused': isPaused,
              'PlayMethod': 'DirectPlay',
            }),
          )
          .timeout(const Duration(seconds: 6));
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) { return false; }
  }
}
