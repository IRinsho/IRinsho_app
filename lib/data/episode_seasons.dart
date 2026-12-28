import 'emby_service.dart';

/// Season zero contains specials. Keep specials after numbered seasons.
Map<int, List<EmbyMediaItem>> groupEpisodesBySeason(List<EmbyMediaItem> episodes) {
  final groups = <int, List<EmbyMediaItem>>{};
  for (final episode in episodes) {
    groups.putIfAbsent(episode.parentIndexNumber, () => []).add(episode);
  }
  int seasonOrder(int n) => n == 0 ? 2 : n < 0 ? 1 : 0;
  final seasons = groups.keys.toList()..sort((a, b) {
    final order = seasonOrder(a).compareTo(seasonOrder(b));
    return order != 0 ? order : a.compareTo(b);
  });
  for (final group in groups.values) {
    group.sort((a, b) {
      if ((a.indexNumber <= 0) != (b.indexNumber <= 0)) return a.indexNumber <= 0 ? 1 : -1;
      final order = a.indexNumber.compareTo(b.indexNumber);
      if (order != 0) return order;
      final name = a.name.compareTo(b.name);
      return name != 0 ? name : a.id.compareTo(b.id);
    });
  }
  return {for (final season in seasons) season: groups[season]!};
}

EmbyMediaItem? preferredEpisode(List<EmbyMediaItem> episodes) {
  for (final episode in episodes) {
    if (episode.playbackPositionTicks > 0 && !episode.played) return episode;
  }
  for (final episode in episodes) {
    if (!episode.played) return episode;
  }
  return episodes.isEmpty ? null : episodes.first;
}

String seasonLabel(int number) => number < 0 ? '未分季' : number == 0 ? '特别篇' : '第 $number 季';
