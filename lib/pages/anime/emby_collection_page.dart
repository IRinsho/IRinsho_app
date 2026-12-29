import 'package:flutter/material.dart';

import '../../data/emby_service.dart';
import '../../state/app_settings.dart';
import '../../theme/ir_theme.dart';
import '../../widgets/lumi_media.dart';
import '../../widgets/lumi_ui.dart';

class EmbyCollectionPage extends StatelessWidget {
  final EmbyView view;
  final AppSettings settings;
  final ValueChanged<EmbyMediaItem> onSelect;

  const EmbyCollectionPage({
    super.key,
    required this.view,
    required this.settings,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        title: Text(
          view.name,
          style: TextStyle(color: p.ink, fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: LumiConstrainedBody(
        child: FutureBuilder<List<EmbyMediaItem>>(
          future: EmbyService.fetchLibrary(
            serverUrl: settings.embyServerUrl,
            apiKey: settings.embyApiKey,
            userId: settings.embyUserId,
            animeOnly: false,
            parentId: view.id,
          ),
          builder: (_, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return Center(child: CircularProgressIndicator(color: p.accentLight));
            }
            final items = snap.data ?? const [];
            return GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 150,
                mainAxisSpacing: 14,
                crossAxisSpacing: 12,
                childAspectRatio: 0.56,
              ),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final item = items[i];
                return LumiPosterCard(
                  image: EmbyService.imageUrl(settings.embyServerUrl, item.id),
                  title: item.displayTitle,
                  heroTag: ('collection', view.id, item.id),
                  onTap: () => onSelect(item),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
