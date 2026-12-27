import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class AppMeta {
  static const String version = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '0.2.0',
  );
  static const int build = int.fromEnvironment(
    'APP_BUILD',
    defaultValue: 0,
  );

  static String get displayLabel => build > 0 ? 'v$version (Build $build)' : 'v$version';
}

class UpdateInfo {
  final String tag;
  final String name;
  final String notes;
  final String downloadUrl;
  final String releasePageUrl;
  final int remoteBuild;
  final bool hasUpdate;

  const UpdateInfo({
    required this.tag,
    required this.name,
    required this.notes,
    required this.downloadUrl,
    required this.releasePageUrl,
    required this.remoteBuild,
    required this.hasUpdate,
  });
}

class UpdateService {
  static const _kPromptedTag = 'ir_update_prompted_tag_v1';
  static const _repoOwner = 'IRinsho';
  static const _repoName = 'IRinsho_app';

  static int _parseBuildFromTag(String tag) {
    final m = RegExp(r'-b(\d+)$').firstMatch(tag);
    if (m != null) return int.tryParse(m.group(1)!) ?? 0;
    final plus = RegExp(r'\+(\d+)$').firstMatch(tag);
    if (plus != null) return int.tryParse(plus.group(1)!) ?? 0;
    return 0;
  }

  static Future<UpdateInfo> checkLatest() async {
    final uri = Uri.https(
      'api.github.com',
      '/repos/$_repoOwner/$_repoName/releases/latest',
    );
    try {
      final res = await http.get(
        uri,
        headers: const {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'IRinshoApp/${AppMeta.version} (Android)',
          'X-GitHub-Api-Version': '2022-11-28',
        },
      ).timeout(const Duration(seconds: 12));

      if (res.statusCode == 403 || res.statusCode == 429) {
        throw Exception('GitHub API 暂时限流（HTTP ${res.statusCode}），请稍后再试');
      }
      if (res.statusCode == 404) {
        throw Exception('仓库还没有发布任何正式 Release');
      }
      if (res.statusCode != 200) {
        throw Exception('检查更新失败（HTTP ${res.statusCode}）');
      }

      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final tag = (json['tag_name'] as String? ?? '').trim();
      final name = (json['name'] as String? ?? tag).trim();
      final notes = (json['body'] as String? ?? '').trim();
      final pageUrl = (json['html_url'] as String? ?? '').trim();
      final remoteBuild = _parseBuildFromTag(tag);

      String apkUrl = '';
      final assets = json['assets'] as List? ?? const [];
      for (final item in assets) {
        if (item is! Map) continue;
        final fileName = (item['name'] as String? ?? '').toLowerCase();
        final url = (item['browser_download_url'] as String? ?? '').trim();
        if (fileName.contains('arm64-v8a') && fileName.endsWith('.apk') && url.isNotEmpty) {
          apkUrl = url;
          break;
        }
        if (apkUrl.isEmpty && fileName.endsWith('.apk') && url.isNotEmpty) {
          apkUrl = url;
        }
      }

      final hasUpdate = remoteBuild > 0
          ? remoteBuild > AppMeta.build
          : (tag.isNotEmpty && tag != 'v${AppMeta.version}');

      return UpdateInfo(
        tag: tag,
        name: name.isEmpty ? tag : name,
        notes: notes.isEmpty ? '包含体验优化与问题修复。' : notes,
        downloadUrl: apkUrl.isNotEmpty ? apkUrl : pageUrl,
        releasePageUrl: pageUrl,
        remoteBuild: remoteBuild,
        hasUpdate: hasUpdate,
      );
    } on TimeoutException {
      throw Exception('检查更新超时，请稍后重试');
    } on SocketException {
      throw Exception('网络连接不可用，无法检查更新');
    } on FormatException {
      throw Exception('版本信息解析失败');
    }
  }

  static Future<bool> shouldAutoPrompt(String tag) async {
    if (tag.isEmpty) return false;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kPromptedTag) != tag;
  }

  static Future<void> markPrompted(String tag) async {
    if (tag.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kPromptedTag, tag);
  }

  static Future<bool> openDownload(UpdateInfo info) async {
    final target = info.downloadUrl.isNotEmpty ? info.downloadUrl : info.releasePageUrl;
    final uri = Uri.tryParse(target);
    if (uri == null) return false;
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
