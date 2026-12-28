import 'dart:convert';

import 'package:http/http.dart' as http;

import 'emby_service.dart';

class PlaybackChapter {
  final Duration start;
  final String name;
  final String? imageUrl;

  const PlaybackChapter(this.start, this.name, this.imageUrl);
}

Future<List<PlaybackChapter>> fetchPlaybackChapters({
  required String server, required String apiKey, required String itemId,
}) async {
  final base = EmbyService.normalizeServer(server);
  final uri = Uri.parse('$base/Items').replace(queryParameters: {
    'Ids': itemId, 'Fields': 'Chapters', 'api_key': apiKey,
  });
  final response = await http.get(uri).timeout(const Duration(seconds: 10));
  if (response.statusCode != 200) return const [];
  final data = jsonDecode(response.body) as Map<String, dynamic>;
  final items = data['Items'] as List?;
  if (items == null || items.isEmpty) return const [];
  final chapters = (items.first as Map<String, dynamic>)['Chapters'] as List? ?? const [];
  final result = <PlaybackChapter>[];
  for (var i = 0; i < chapters.length; i++) {
    final chapter = chapters[i] as Map<String, dynamic>;
    final ticks = (chapter['StartPositionTicks'] as num?)?.toInt() ?? 0;
    final image = (chapter['ImageTag'] as String?)?.isNotEmpty ?? false;
    result.add(PlaybackChapter(Duration(microseconds: ticks ~/ 10), chapter['Name'] as String? ?? '章节 ${i + 1}',
      image ? Uri.parse('$base/Items/$itemId/Images/Chapter/$i').replace(queryParameters: {
        'maxWidth': '320', 'api_key': apiKey,
      }).toString() : null));
  }
  result.sort((a, b) => a.start.compareTo(b.start));
  return result;
}
