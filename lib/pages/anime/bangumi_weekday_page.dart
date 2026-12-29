import 'package:flutter/material.dart';

import '../../data/bangumi_service.dart';
import '../../state/app_settings.dart';
import '../../theme/ir_theme.dart';
import '../../widgets/bounce_tap.dart';
import '../../widgets/lumi_ui.dart';
import '../../widgets/media_logo_title.dart';

class BangumiWeekdayPage extends StatefulWidget {
  final BangumiDay day;
  final Map<int, int> watched;
  final AppSettings settings;
  final Future<void> Function(int id, int ep) onUpdateWatched;

  const BangumiWeekdayPage({
    super.key,
    required this.day,
    required this.watched,
    required this.settings,
    required this.onUpdateWatched,
  });

  @override
  State<BangumiWeekdayPage> createState() => _BangumiWeekdayPageState();
}

class _BangumiWeekdayPageState extends State<BangumiWeekdayPage> {
  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        title: Text(
          '${widget.day.label} · 新番播出',
          style: TextStyle(color: p.ink, fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: LumiConstrainedBody(
        child: GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 200,
            mainAxisSpacing: 14,
            crossAxisSpacing: 12,
            childAspectRatio: 0.66,
          ),
          itemCount: widget.day.items.length,
          itemBuilder: (_, i) {
            final a = widget.day.items[i];
            final ep = widget.watched[a.id] ?? 0;
            return BounceTap(
              enabled: widget.settings.springMotion,
              onTap: () => _showBangumiDetailSheet(a, ep),
              child: Container(
                decoration: BoxDecoration(
                  color: p.panel,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: p.line),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    LumiNetworkImage(
                      url: a.imageUrl,
                      cacheWidth: 360,
                      fallbackIcon: Icons.live_tv_outlined,
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [0.4, 1.0],
                          colors: [Colors.transparent, Color(0xE0000000)],
                        ),
                      ),
                    ),
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.68),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          a.airDate.isNotEmpty ? '更新：${a.airDate}' : widget.day.label,
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 10,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          MediaLogoTitle(
                            tmdbApiKey: widget.settings.tmdbApiKey,
                            title: a.displayName,
                            altTitle: a.name,
                            maxHeight: 34,
                            maxWidth: 140,
                            fallbackStyle: const TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Text(
                                ep > 0 ? '看到第 $ep 集' : '点击看简介',
                                style: const TextStyle(color: Colors.white70, fontSize: 11),
                              ),
                              const Spacer(),
                              GestureDetector(
                                onTap: () async {
                                  await widget.onUpdateWatched(a.id, ep + 1);
                                  if (mounted) setState(() {});
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: p.accent,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '+1 集',
                                    style: TextStyle(
                                      color: p.isDark ? const Color(0xFF101114) : Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _showBangumiDetailSheet(BangumiAnime a, int ep) {
    final p = IrPalette.of(context);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Container(
          constraints: const BoxConstraints(maxHeight: 540),
          decoration: BoxDecoration(
            color: p.panelElevated,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 92,
                        height: 128,
                        child: LumiNetworkImage(
                          url: a.imageUrl,
                          cacheWidth: 240,
                          fallbackIcon: Icons.live_tv_outlined,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          MediaLogoTitle(
                            tmdbApiKey: widget.settings.tmdbApiKey,
                            title: a.displayName,
                            altTitle: a.name,
                            maxHeight: 48,
                            maxWidth: 200,
                            fallbackStyle: TextStyle(color: p.ink, fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 6),
                          if (a.name.isNotEmpty && a.name != a.displayName)
                            Text(a.name, style: TextStyle(color: p.ink3, fontSize: 12)),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(color: p.panel, borderRadius: BorderRadius.circular(999)),
                                child: Text(widget.day.label, style: TextStyle(color: p.ink, fontSize: 11)),
                              ),
                              if (a.airDate.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: p.panel, borderRadius: BorderRadius.circular(999)),
                                  child: Text('开播 ${a.airDate}', style: TextStyle(color: p.ink2, fontSize: 11)),
                                ),
                              if (a.score > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: const Color(0xFFF5C518), borderRadius: BorderRadius.circular(999)),
                                  child: Text(
                                    '评分 ${a.score.toStringAsFixed(1)}',
                                    style: const TextStyle(color: Colors.black, fontSize: 11, fontWeight: FontWeight.w800),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text('简介', style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text(
                  a.summary.trim().isNotEmpty ? a.summary.trim() : 'Bangumi 暂未收录该番剧的文字简介。',
                  style: TextStyle(color: p.ink2, fontSize: 13.5, height: 1.58),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () async {
                          await widget.onUpdateWatched(a.id, ep + 1);
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          if (mounted) setState(() {});
                        },
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(ep > 0 ? '看到第 ${ep + 1} 集' : '标记已看第 1 集'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
