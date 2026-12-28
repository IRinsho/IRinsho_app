import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/archive_models.dart';
import '../theme/ir_theme.dart';

class ArchiveVideosPage extends StatelessWidget {
  final ArchiveData data;

  const ArchiveVideosPage({super.key, required this.data});

  Future<void> _open(BuildContext context, VideoItem video) async {
    final source = [video.src, video.embed, video.douyin]
        .firstWhere((s) => s.trim().isNotEmpty, orElse: () => '');
    final uri = Uri.tryParse(data.site.resolveUrl(source));
    var opened = false;
    if (source.isNotEmpty && uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
      try {
        opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}
    }
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('无法打开视频链接')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('档案影像')),
      body: data.videos.isEmpty
          ? const Center(child: Text('暂无影像'))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: data.videos.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final video = data.videos[index];
                return Card(
                  color: p.panel,
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(12),
                    leading: SizedBox(
                      width: 76,
                      height: 52,
                      child: video.poster.isEmpty
                          ? const Icon(Icons.movie_outlined)
                          : Image.network(
                              data.site.resolveUrl(video.poster),
                              fit: BoxFit.cover,
                              cacheWidth: 180,
                              errorBuilder: (_, __, ___) => const Icon(Icons.movie_outlined),
                            ),
                    ),
                    title: Text(video.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text(video.category),
                    trailing: const Icon(Icons.open_in_new_rounded),
                    onTap: () => _open(context, video),
                  ),
                );
              },
            ),
    );
  }
}
