import 'package:flutter_test/flutter_test.dart';
import 'package:irinsho_app/data/emby_service.dart';
import 'package:irinsho_app/data/episode_seasons.dart';

EmbyMediaItem episode(int season, int number, {int ticks = 0, bool played = false}) =>
    EmbyMediaItem.fromJson({
      'Id': '$season-$number', 'Name': 'Episode $number', 'Type': 'Episode',
      'ParentIndexNumber': season, 'IndexNumber': number,
      'UserData': {'PlaybackPositionTicks': ticks, 'Played': played},
    });

void main() {
  test('unknown seasons appear before specials', () {
    final groups = groupEpisodesBySeason([episode(0, 1), episode(-1, 1), episode(2, 1)]);
    expect(groups.keys, [2, -1, 0]);
    expect(seasonLabel(-1), '未分季');
  });
  test('groups and sorts seasons, keeping specials last', () {
    final groups = groupEpisodesBySeason([
      episode(2, 2), episode(0, 1), episode(1, 2), episode(2, 1), episode(1, 1),
    ]);
    expect(groups.keys.toList(), [1, 2, 0]);
    expect(groups[2]!.map((e) => e.indexNumber).toList(), [1, 2]);
    expect(seasonLabel(0), '特别篇');
  });

  test('resumes an in-progress episode before unwatched or played episodes', () {
    final resumed = episode(2, 3, ticks: 120000000);
    expect(preferredEpisode([episode(1, 1, played: true), episode(2, 1), resumed]), resumed);
    expect(preferredEpisode([]), isNull);
  });
}
