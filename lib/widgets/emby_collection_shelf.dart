import 'package:flutter/material.dart';

import '../data/emby_service.dart';
import '../state/app_settings.dart';
import 'bounce_tap.dart';
class EmbyCollectionShelf extends StatefulWidget {
  final EmbyView view;
  final AppSettings settings;
  final VoidCallback onViewAll;
  final ValueChanged<EmbyMediaItem> onSelectItem;

  const EmbyCollectionShelf({
    required this.view,
    required this.settings,
    required this.onViewAll,
    required this.onSelectItem,
  });

  @override
  State<EmbyCollectionShelf> createState() => EmbyCollectionShelfState();
}

class EmbyCollectionShelfState extends State<EmbyCollectionShelf> {
  late Future<List<EmbyMediaItem>> _future;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  @override
  void didUpdateWidget(covariant EmbyCollectionShelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.view.id != widget.view.id ||
        oldWidget.settings.embyServerUrl != widget.settings.embyServerUrl) {
      _future = _fetch();
    }
  }

  Future<List<EmbyMediaItem>> _fetch() {
    final s = widget.settings;
    return EmbyService.fetchLibrary(
      serverUrl: s.embyServerUrl,
      apiKey: s.embyApiKey,
      userId: s.embyUserId,
      animeOnly: false,
      parentId: widget.view.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = isDark ? Colors.white : const Color(0xFF111827);
    final subColor = isDark ? Colors.white54 : const Color(0xFF6B7280);
    final actionColor = isDark ? Colors.white70 : const Color(0xFF4B5563);
    final placeholderColor = isDark ? const Color(0xFF181B2A) : const Color(0xFFE5E7EB);

    return FutureBuilder<List<EmbyMediaItem>>(
      future: _future,
      builder: (_, snap) {
        final items = snap.data ?? const [];
        if (snap.connectionState == ConnectionState.done && items.isEmpty) {
          return const SizedBox.shrink();
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 20, 14, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.view.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: titleColor, fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                  ),
                  TextButton(
                    onPressed: widget.onViewAll,
                    style: TextButton.styleFrom(
                      foregroundColor: actionColor,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('全部', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        SizedBox(width: 2),
                        Icon(Icons.chevron_right_rounded, size: 17),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            RepaintBoundary(
              child: SizedBox(
                height: 214,
                child: snap.connectionState == ConnectionState.waiting && items.isEmpty
                    ? const Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF60A5FA)),
                        ),
                      )
                    : ListView.separated(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        itemCount: items.take(15).length,
                        separatorBuilder: (_, __) => const SizedBox(width: 11),
                        itemBuilder: (_, i) {
                          final item = items[i];
                          return BounceTap(
                            enabled: s.springMotion,
                            onTap: () => widget.onSelectItem(item),
                            child: SizedBox(
                              width: 114,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(13),
                                    child: AspectRatio(
                                      aspectRatio: 0.68,
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          Hero(tag: ('shelf', widget.view.id, item.id), child: Image.network(
                                            EmbyService.imageUrl(s.embyServerUrl, item.id),
                                            fit: BoxFit.cover,
                                            cacheWidth: 320,
                                            errorBuilder: (_, __, ___) => Container(color: placeholderColor),
                                          )),
                                          if (item.communityRating > 0)
                                            Positioned(
                                              top: 6,
                                              left: 6,
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: Colors.black.withValues(alpha: 0.68),
                                                  borderRadius: BorderRadius.circular(999),
                                                ),
                                                child: Text(
                                                  item.communityRating.toStringAsFixed(1),
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          if (item.episodeCount > 0)
                                            Positioned(
                                              bottom: 6,
                                              left: 6,
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: Colors.black.withValues(alpha: 0.68),
                                                  borderRadius: BorderRadius.circular(999),
                                                ),
                                                child: Text(
                                                  '${item.episodeCount} 集',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    item.displayTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: titleColor, fontSize: 12.5, fontWeight: FontWeight.w600),
                                  ),
                                  if (item.productionYear > 0)
                                    Text(
                                      '${item.productionYear}',
                                      style: TextStyle(color: subColor, fontSize: 11),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        );
      },
    );
  }
}
