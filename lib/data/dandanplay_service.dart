import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class DanmakuComment {
  final double timeSec;
  final int mode; // 1 = scroll, 4 = bottom, 5 = top
  final Color color;
  final String text;

  const DanmakuComment({
    required this.timeSec,
    required this.mode,
    required this.color,
    required this.text,
  });
}

class DandanEpisodeHit {
  final int episodeId;
  final String animeTitle;
  final String episodeTitle;

  const DandanEpisodeHit({
    required this.episodeId,
    required this.animeTitle,
    required this.episodeTitle,
  });
}

class DandanplayService {
  static const _host = 'https://api.dandanplay.net';

  static Map<String, String> _headers({
    required String path,
    String appId = '',
    String appSecret = '',
  }) {
    final headers = <String, String>{
      'Accept': 'application/json',
      'User-Agent': 'IRinshoApp/0.3.1 (Android)',
    };
    final id = appId.trim();
    final secret = appSecret.trim();
    if (id.isNotEmpty && secret.isNotEmpty) {
      final ts = (DateTime.now().millisecondsSinceEpoch ~/ 1000).toString();
      final sigBytes = utf8.encode('$id$ts$path$secret');
      final signature = base64Encode(sha256.convert(sigBytes).bytes);
      headers['X-AppId'] = id;
      headers['X-Timestamp'] = ts;
      headers['X-Signature'] = signature;
    }
    return headers;
  }

  /// 通过番剧名（可选集数）在弹弹Play搜索匹配的剧集列表
  static Future<List<DandanEpisodeHit>> searchEpisodes({
    required String anime,
    int? episodeNumber,
    String appId = '',
    String appSecret = '',
  }) async {
    final q = anime.trim();
    if (q.isEmpty) return const [];

    const path = '/api/v2/search/episodes';
    final params = <String, String>{'anime': q};
    if (episodeNumber != null && episodeNumber > 0) {
      params['episode'] = episodeNumber.toString();
    }

    final uri = Uri.parse('$_host$path').replace(queryParameters: params);
    final resp = await http
        .get(uri, headers: _headers(path: path, appId: appId, appSecret: appSecret))
        .timeout(const Duration(seconds: 12));

    if (resp.statusCode == 401 || resp.statusCode == 403) {
      throw Exception('弹弹Play 需要鉴权，请在设置中填写 AppId 和 AppSecret');
    }
    if (resp.statusCode != 200) {
      throw Exception('弹幕搜索失败 (HTTP ${resp.statusCode})');
    }

    final json = jsonDecode(resp.body) as Map<String, dynamic>;
    final animes = json['animes'] as List<dynamic>? ?? const [];
    final hits = <DandanEpisodeHit>[];
    for (final a in animes) {
      if (a is! Map<String, dynamic>) continue;
      final animeTitle = a['animeTitle'] as String? ?? '';
      final eps = a['episodes'] as List<dynamic>? ?? const [];
      for (final e in eps) {
        if (e is! Map<String, dynamic>) continue;
        final epId = (e['episodeId'] as num?)?.toInt();
        if (epId == null) continue;
        hits.add(
          DandanEpisodeHit(
            episodeId: epId,
            animeTitle: animeTitle,
            episodeTitle: e['episodeTitle'] as String? ?? '',
          ),
        );
      }
    }
    return hits;
  }

  /// 获取指定剧集的弹幕列表（按时间升序排列）
  static Future<List<DanmakuComment>> fetchComments({
    required int episodeId,
    String appId = '',
    String appSecret = '',
  }) async {
    final path = '/api/v2/comment/$episodeId';
    final uri = Uri.parse('$_host$path').replace(
      queryParameters: {'withRelated': 'true', 'chConvert': '1'},
    );
    final resp = await http
        .get(uri, headers: _headers(path: path, appId: appId, appSecret: appSecret))
        .timeout(const Duration(seconds: 15));

    if (resp.statusCode == 401 || resp.statusCode == 403) {
      throw Exception('弹弹Play 需要鉴权，请在设置中填写 AppId 和 AppSecret');
    }
    if (resp.statusCode != 200) {
      throw Exception('弹幕加载失败 (HTTP ${resp.statusCode})');
    }

    final json = jsonDecode(resp.body) as Map<String, dynamic>;
    final rawComments = json['comments'] as List<dynamic>? ?? const [];
    final parsed = <DanmakuComment>[];

    for (final item in rawComments) {
      if (item is! Map<String, dynamic>) continue;
      final p = item['p'] as String? ?? '';
      final text = (item['m'] as String? ?? '').trim();
      if (text.isEmpty || p.isEmpty) continue;

      final parts = p.split(',');
      final timeSec = double.tryParse(parts[0]) ?? 0;
      final mode = parts.length > 1 ? (int.tryParse(parts[1]) ?? 1) : 1;
      final colorInt = parts.length > 2 ? (int.tryParse(parts[2]) ?? 0xFFFFFF) : 0xFFFFFF;

      parsed.add(
        DanmakuComment(
          timeSec: timeSec,
          mode: mode,
          color: Color(0xFF000000 | (colorInt & 0xFFFFFF)),
          text: text,
        ),
      );
    }

    parsed.sort((a, b) => a.timeSec.compareTo(b.timeSec));
    return parsed;
  }
}
