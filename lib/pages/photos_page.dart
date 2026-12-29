import 'package:flutter/material.dart';

import '../data/archive_models.dart';
import '../state/app_settings.dart';
import '../theme/ir_theme.dart';
import '../widgets/lumi_ui.dart';
import 'photo_viewer.dart';

class PhotosPage extends StatefulWidget {
  final ArchiveData data;
  final AppSettings settings;

  const PhotosPage({super.key, required this.data, required this.settings});

  @override
  State<PhotosPage> createState() => _PhotosPageState();
}

class _PhotosPageState extends State<PhotosPage> {
  String _album = '全部';

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    final albums = widget.data.albums;
    final items = widget.data.photos.where((item) => _album == '全部' || item.album == _album).toList();

    return SafeArea(
      bottom: false,
      child: LumiConstrainedBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'LumiArk',
                    style: TextStyle(fontSize: 11, letterSpacing: 2, color: p.accentLight, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '留住的画面 (${items.length})',
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: p.ink),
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
                      selectedColor: p.accent.withValues(alpha: p.isDark ? 0.34 : 0.16),
                      backgroundColor: p.panel,
                      labelStyle: TextStyle(color: active ? p.ink : p.ink2, fontSize: 12.5),
                      side: BorderSide(color: active ? p.accentLight : p.line),
                    );
                  },
                ),
              ),
            const SizedBox(height: 12),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text('同步最新 archive.json 后显示相册图片', style: TextStyle(color: p.ink3)),
                    )
                  : GridView.builder(
                      padding: EdgeInsets.fromLTRB(20, 4, 20, lumiDockBottomPadding(context)),
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 220,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 0.85,
                      ),
                      itemCount: items.length,
                      itemBuilder: (_, i) {
                        final photo = items[i];
                        final url = widget.data.site.resolveUrl(photo.src);
                        return LumiCard(
                          springMotion: widget.settings.springMotion,
                          radius: 18,
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                            builder: (_) => PhotoViewer(
                              url: url,
                              title: photo.title,
                              heroTag: ('photo', photo.file, photo.src),
                            ),
                          )),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Hero(
                                  tag: ('photo', photo.file, photo.src),
                                  child: LumiNetworkImage(
                                    url: url,
                                    width: double.infinity,
                                    cacheWidth: 480,
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(10),
                                child: Text(
                                  photo.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: p.ink, fontSize: 13, fontWeight: FontWeight.w500),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
