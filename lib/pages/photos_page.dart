import 'package:flutter/material.dart';

import '../data/archive_models.dart';
import '../theme/ir_theme.dart';

class PhotosPage extends StatefulWidget {
  final ArchiveData data;

  const PhotosPage({super.key, required this.data});

  @override
  State<PhotosPage> createState() => _PhotosPageState();
}

class _PhotosPageState extends State<PhotosPage> {
  String _album = '全部';

  @override
  Widget build(BuildContext context) {
    final albums = widget.data.albums;
    final items = widget.data.photos.where((p) => _album == '全部' || p.album == _album).toList();

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'GALLERY / 03',
                  style: TextStyle(fontSize: 11, letterSpacing: 2, color: IrColors.accentLight),
                ),
                const SizedBox(height: 6),
                Text(
                  '留住的画面 (${items.length})',
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: IrColors.ink),
                ),
              ],
            ),
          ),
          if (albums.length > 1)
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: albums.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final a = albums[i];
                  final active = a == _album;
                  return ChoiceChip(
                    label: Text(a),
                    selected: active,
                    onSelected: (_) => setState(() => _album = a),
                    selectedColor: const Color(0x406B5BFF),
                    backgroundColor: IrColors.panel,
                    labelStyle: TextStyle(color: active ? IrColors.ink : IrColors.ink2, fontSize: 12.5),
                    side: BorderSide(color: active ? IrColors.accentLight : IrColors.line),
                  );
                },
              ),
            ),
          const SizedBox(height: 12),
          Expanded(
            child: items.isEmpty
                ? const Center(
                    child: Text('同步最新 archive.json 后显示相册图片', style: TextStyle(color: IrColors.ink3)),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 108),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.85,
                    ),
                    itemCount: items.length,
                    itemBuilder: (_, i) {
                      final p = items[i];
                      final url = widget.data.site.resolveUrl(p.src);
                      return InkWell(
                        onTap: () => showDialog(
                          context: context,
                          builder: (_) => Dialog(
                            backgroundColor: IrColors.bg2,
                            insetPadding: const EdgeInsets.all(16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                InteractiveViewer(
                                  child: Image.network(url, fit: BoxFit.contain),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Text(
                                    p.title,
                                    style: const TextStyle(color: IrColors.ink, fontSize: 15),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          decoration: BoxDecoration(
                            color: IrColors.panel,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: IrColors.line),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Image.network(
                                  url,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const Center(
                                    child: Icon(Icons.broken_image_outlined, color: IrColors.ink3),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(10),
                                child: Text(
                                  p.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: IrColors.ink, fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
