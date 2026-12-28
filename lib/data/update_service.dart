import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class AppMeta {
  static const String version = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '0.12.0',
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
  final bool isDirectApk;

  const UpdateInfo({
    required this.tag,
    required this.name,
    required this.notes,
    required this.downloadUrl,
    required this.releasePageUrl,
    required this.remoteBuild,
    required this.hasUpdate,
    this.isDirectApk = false,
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
        isDirectApk: apkUrl.isNotEmpty,
      );
    } on TimeoutException {
      throw Exception('检查更新超时，请稍后重试');
    } on SocketException {
      throw Exception('网络连接不可用，无法检查更新');
    } on FormatException {
      throw Exception('版本信息解析失败');
    }
  }

  /// 应用内流式下载 APK 并直接唤起系统安装器（不跳转浏览器）
  static Future<void> downloadAndInstall(
    UpdateInfo info, {
    required void Function(double progress, String status) onProgress,
  }) async {
    if (!info.isDirectApk || info.downloadUrl.isEmpty) {
      throw Exception('该版本未找到直接可用的 APK 安装包');
    }
    final client = http.Client();
    IOSink? sink;
    try {
      onProgress(0.0, '正在连接下载服务器…');
      final req = http.Request('GET', Uri.parse(info.downloadUrl));
      req.headers['User-Agent'] = 'IRinshoApp/${AppMeta.version} (Android)';
      final res = await client.send(req).timeout(const Duration(seconds: 25));

      if (res.statusCode != 200) {
        throw Exception('下载失败（HTTP ${res.statusCode}）');
      }

      final totalBytes = res.contentLength ?? 0;
      final dir = await getTemporaryDirectory();
      final safeTag = info.tag.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final file = File('${dir.path}/irinsho_update_$safeTag.apk');
      if (await file.exists()) {
        await file.delete();
      }
      sink = file.openWrite();

      int received = 0;
      await for (final chunk in res.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (totalBytes > 0) {
          final pct = (received / totalBytes).clamp(0.0, 1.0);
          final recvMb = (received / (1024 * 1024)).toStringAsFixed(1);
          final totalMb = (totalBytes / (1024 * 1024)).toStringAsFixed(1);
          onProgress(pct, '下载中 $recvMb / $totalMb MB（${(pct * 100).round()}%）');
        } else {
          final recvMb = (received / (1024 * 1024)).toStringAsFixed(1);
          onProgress(0.0, '下载中 $recvMb MB…');
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;

      onProgress(1.0, '下载完成，正在拉起安装器…');
      final openRes = await OpenFilex.open(
        file.path,
        type: 'application/vnd.android.package-archive',
      );
      if (openRes.type != ResultType.done) {
        throw Exception('无法打开安装器：${openRes.message}');
      }
    } on TimeoutException {
      throw Exception('下载连接超时，请检查网络后重试');
    } on SocketException {
      throw Exception('网络连接中断，下载失败');
    } finally {
      try {
        await sink?.close();
      } catch (_) {}
      client.close();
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
