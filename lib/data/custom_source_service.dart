import 'dart:convert';

import 'package:http/http.dart' as http;

class CustomEpisode {
  final String name;
  final String url;
  final int index;

  const CustomEpisode({
    required this.name,
    required this.url,
    required this.index,
  });
}

class CustomMediaItem {
  final String title;
  final String cover;
  final List<CustomEpisode> episodes;

  const CustomMediaItem({
    required this.title,
    required this.cover,
    required this.episodes,
  });
}

class CustomSourceService {
  /// 判断输入是否为可直接在线播放的视频直链
  static bool isDirectStreamUrl(String input) {
    final s = input.trim().toLowerCase();
    if (!s.startsWith('http://') && !s.startsWith('https://')) return false;
    return s.contains('.m3u8') || s.contains('.mp4') || s.contains('.mkv') || s.contains('.webm');
  }

  /// 调用用户自定义的 JSON / 标准 CMS VOD API 搜索片源
  /// 兼容两种格式：
  /// 1. 标准 CMS：`{ "list": [ { "vod_name", "vod_pic", "vod_play_from", "vod_play_url" } ] }`
  /// 2. 简洁 JSON：`{ "items": [ { "title", "cover", "episodes": [ { "name", "url" } ] } ] }` 或直接数组
  static Future<List<CustomMediaItem>> search({
    required String apiUrl,
    required String keyword,
  }) async {
    final base = apiUrl.trim();
    if (base.isEmpty) {
      throw Exception('请先填写自定义 JSON / CMS 在线源地址');
    }

    final parsedBase = Uri.tryParse(base);
    if (parsedBase == null || (!parsedBase.isScheme('http') && !parsedBase.isScheme('https'))) {
      throw Exception('在线源地址格式无效');
    }

    final qp = Map<String, String>.from(parsedBase.queryParameters);
    final q = keyword.trim();
    if (q.isNotEmpty) {
      qp.putIfAbsent('ac', () => 'detail');
      qp['wd'] = q;
    } else {
      qp.putIfAbsent('ac', () => 'detail');
    }

    final uri = parsedBase.replace(queryParameters: qp);
    final resp = await http.get(uri, headers: {'Accept': 'application/json'}).timeout(const Duration(seconds: 12));
    if (resp.statusCode != 200) {
      throw Exception('在线源请求失败 (HTTP ${resp.statusCode})');
    }

    final dynamic decoded = jsonDecode(resp.body);
    if (decoded is List) {
      return _parseSimpleList(decoded);
    }
    if (decoded is Map<String, dynamic>) {
      if (decoded['list'] is List) {
        return _parseCmsList(decoded['list'] as List<dynamic>);
      }
      if (decoded['items'] is List) {
        return _parseSimpleList(decoded['items'] as List<dynamic>);
      }
      if (decoded['data'] is List) {
        return _parseSimpleList(decoded['data'] as List<dynamic>);
      }
    }
    return const [];
  }

  static List<CustomMediaItem> _parseSimpleList(List<dynamic> list) {
    final out = <CustomMediaItem>[];
    for (final raw in list) {
      if (raw is! Map<String, dynamic>) continue;
      final title = (raw['title'] ?? raw['name'] ?? '').toString().trim();
      if (title.isEmpty) continue;
      final cover = (raw['cover'] ?? raw['poster'] ?? raw['pic'] ?? '').toString().trim();
      final rawEps = raw['episodes'] as List<dynamic>? ?? const [];
      final eps = <CustomEpisode>[];
      for (var i = 0; i < rawEps.length; i++) {
        final e = rawEps[i];
        if (e is! Map<String, dynamic>) continue;
        final url = (e['url'] ?? '').toString().trim();
        if (url.isEmpty) continue;
        final epName = (e['name'] ?? e['title'] ?? '第${i + 1}集').toString().trim();
        eps.add(CustomEpisode(name: epName, url: url, index: i + 1));
      }
      if (eps.isNotEmpty) {
        out.add(CustomMediaItem(title: title, cover: cover, episodes: eps));
      }
    }
    return out;
  }

  static List<CustomMediaItem> _parseCmsList(List<dynamic> list) {
    final out = <CustomMediaItem>[];
    for (final raw in list) {
      if (raw is! Map<String, dynamic>) continue;
      final title = (raw['vod_name'] ?? '').toString().trim();
      if (title.isEmpty) continue;
      final cover = (raw['vod_pic'] ?? '').toString().trim();
      final playUrlRaw = (raw['vod_play_url'] ?? '').toString();
      if (playUrlRaw.isEmpty) continue;

      // 多条线路以 $$$ 分隔，优先挑包含 m3u8 链接最多的线路
      final groups = playUrlRaw.split(r'$$$');
      List<CustomEpisode> bestEps = const [];
      for (final g in groups) {
        final eps = <CustomEpisode>[];
        final entries = g.split('#');
        for (final entry in entries) {
          final pair = entry.split(r'$');
          if (pair.length < 2) continue;
          final name = pair[0].trim();
          final url = pair.sublist(1).join(r'$').trim();
          if (!url.startsWith('http://') && !url.startsWith('https://')) continue;
          eps.add(CustomEpisode(name: name.isEmpty ? '第${eps.length + 1}集' : name, url: url, index: eps.length + 1));
        }
        final m3u8Count = eps.where((e) => e.url.toLowerCase().contains('.m3u8')).length;
        final bestM3u8 = bestEps.where((e) => e.url.toLowerCase().contains('.m3u8')).length;
        if (m3u8Count > bestM3u8 || (m3u8Count == bestM3u8 && eps.length > bestEps.length)) {
          bestEps = eps;
        }
      }

      if (bestEps.isNotEmpty) {
        out.add(CustomMediaItem(title: title, cover: cover, episodes: bestEps));
      }
    }
    return out;
  }
}
