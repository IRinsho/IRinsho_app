import 'emby_service.dart';

/// Season zero contains specials. Keep specials after numbered seasons.
Map<int, List<EmbyMediaItem>> groupEpisodesBySeason(List<EmbyMediaItem> episodes) {
  final groups = <int, List<EmbyMediaItem>>{};
  for (final episode in episodes) {
    groups.putIfAbsent(episode.parentIndexNumber, () => []).add(episode);
  }
  final seasons = groups.keys.toList()
    ..sort((a, b) => a == 0 ? (b == 0 ? 0 : 1) : (b == 0 ? -1 : a.compareTo(b)));
  for (final group in groups.values) {
    group.sort((a, b) {
      final order = a.indexNumber.compareTo(b.indexNumber);
      return order != 0 ? order : a.name.compareTo(b.name);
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

String seasonLabel(int number) => number == 0 ? '特别篇' : '第 $number 季';
