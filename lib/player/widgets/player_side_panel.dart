import 'package:flutter/material.dart';

import '../../data/emby_service.dart';
import '../../data/episode_seasons.dart';
import '../../state/app_settings.dart';

class PlayerSidePanel extends StatelessWidget {
  final int panel, tier;
  final int? season;
  final String currentId;
  final List<EmbyMediaItem> episodes;
  final VoidCallback onClose;
  final ValueChanged<int?> onSeason;
  final ValueChanged<EmbyMediaItem> onEpisode;
  final ValueChanged<double> onTier;
  final List<(String, VoidCallback)> actions;

  const PlayerSidePanel({super.key, required this.panel, required this.tier, required this.season,
    required this.currentId, required this.episodes, required this.onClose, required this.onSeason,
    required this.onEpisode, required this.onTier, required this.actions});

  @override
  Widget build(BuildContext context) {
    final seasons = groupEpisodesBySeason(episodes);
    final selected = seasons.containsKey(season) ? season : seasons.keys.firstOrNull;
    return Material(color: const Color(0xF0181C2B), child: SafeArea(child: Column(children: [
      Row(children: [
        Expanded(child: Padding(padding: const EdgeInsets.only(left: 16), child: Text(panel == 1 ? '选集' : '播放设置',
          style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)))),
        IconButton(onPressed: onClose, icon: const Icon(Icons.close, color: Colors.white70)),
      ]),
      const Divider(color: Colors.white24, height: 1),
      Expanded(child: ListView(children: panel == 1 ? [
        for (final key in seasons.keys) RadioListTile<int>(value: key, groupValue: selected,
          title: Text(seasonLabel(key), style: const TextStyle(color: Colors.white)), onChanged: onSeason),
        for (final ep in seasons[selected] ?? const <EmbyMediaItem>[]) ListTile(
          title: Text('${ep.episodeCode} · ${ep.name}', style: TextStyle(color: ep.id == currentId ? Colors.amber : Colors.white)),
          onTap: () => onEpisode(ep)),
      ] : [
        const ListTile(title: Text('线条锐化', style: TextStyle(color: Colors.white))),
        Slider(value: tier.toDouble(), min: 0, max: 4, divisions: 4,
          label: AppSettings.animeSrLabelFor(tier), onChanged: onTier),
        for (final action in actions) ListTile(title: Text(action.$1, style: const TextStyle(color: Colors.white)),
          onTap: action.$2),
      ])),
    ])));
  }
}
