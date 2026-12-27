class ArchiveSite {
  final String name;
  final String homeTitle;
  final String homeMotto;
  final String baseUrl;

  const ArchiveSite({
    required this.name,
    required this.homeTitle,
    required this.homeMotto,
    required this.baseUrl,
  });

  factory ArchiveSite.fromJson(Map<String, dynamic> json) => ArchiveSite(
        name: json['name'] as String? ?? 'IRinsho',
        homeTitle: json['homeTitle'] as String? ?? 'IRinsho',
        homeMotto: json['homeMotto'] as String? ?? '',
        baseUrl: json['baseUrl'] as String? ?? 'https://irinsho.github.io/IRinsho_web/',
      );

  String resolveUrl(String path) {
    if (path.isEmpty) return '';
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    final base = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
    final rel = path.startsWith('/') ? path.substring(1) : path;
    return '$base$rel';
  }
}

class PhotoItem {
  final String file;
  final String src;
  final String title;
  final String desc;
  final String album;
  final List<String> tags;
  final String date;
  final int w;
  final int h;

  const PhotoItem({
    required this.file,
    required this.src,
    required this.title,
    required this.desc,
    required this.album,
    required this.tags,
    required this.date,
    required this.w,
    required this.h,
  });

  factory PhotoItem.fromJson(Map<String, dynamic> json) => PhotoItem(
        file: json['file'] as String? ?? '',
        src: json['src'] as String? ?? '',
        title: json['title'] as String? ?? '',
        desc: json['desc'] as String? ?? '',
        album: json['album'] as String? ?? '未分类',
        tags: (json['tags'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        date: json['date'] as String? ?? '',
        w: (json['w'] as num?)?.toInt() ?? 0,
        h: (json['h'] as num?)?.toInt() ?? 0,
      );
}

class NoteItem {
  final String id;
  final String title;
  final String category;
  final List<String> tags;
  final String date;
  final bool pinned;
  final bool isCanvas;
  final String cover;
  final String summary;
  final String content;

  const NoteItem({
    required this.id,
    required this.title,
    required this.category,
    required this.tags,
    required this.date,
    required this.pinned,
    required this.isCanvas,
    required this.cover,
    required this.summary,
    required this.content,
  });

  factory NoteItem.fromJson(Map<String, dynamic> json) => NoteItem(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? '未命名笔记',
        category: json['category'] as String? ?? '未分类',
        tags: (json['tags'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        date: json['date'] as String? ?? '',
        pinned: json['pinned'] == true,
        isCanvas: json['isCanvas'] == true,
        cover: json['cover'] as String? ?? '',
        summary: json['summary'] as String? ?? '',
        content: json['content'] as String? ?? '',
      );
}

class VideoItem {
  final String title;
  final String desc;
  final String category;
  final List<String> tags;
  final String date;
  final String duration;
  final String poster;
  final String src;
  final String douyin;
  final String embed;

  const VideoItem({
    required this.title,
    required this.desc,
    required this.category,
    required this.tags,
    required this.date,
    required this.duration,
    required this.poster,
    required this.src,
    required this.douyin,
    required this.embed,
  });

  factory VideoItem.fromJson(Map<String, dynamic> json) => VideoItem(
        title: json['title'] as String? ?? '',
        desc: json['desc'] as String? ?? '',
        category: json['category'] as String? ?? '未分类',
        tags: (json['tags'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        date: json['date'] as String? ?? '',
        duration: json['duration'] as String? ?? '',
        poster: json['poster'] as String? ?? '',
        src: json['src'] as String? ?? '',
        douyin: json['douyin'] as String? ?? '',
        embed: json['embed'] as String? ?? '',
      );
}

class ArchiveData {
  final int version;
  final String generatedAt;
  final ArchiveSite site;
  final List<PhotoItem> photos;
  final List<NoteItem> notes;
  final List<VideoItem> videos;

  const ArchiveData({
    required this.version,
    required this.generatedAt,
    required this.site,
    required this.photos,
    required this.notes,
    required this.videos,
  });

  factory ArchiveData.fromJson(Map<String, dynamic> json) => ArchiveData(
        version: (json['version'] as num?)?.toInt() ?? 1,
        generatedAt: json['generatedAt'] as String? ?? '',
        site: ArchiveSite.fromJson(
          (json['site'] as Map?)?.cast<String, dynamic>() ?? const {},
        ),
        photos: (json['photos'] as List?)
                ?.map((e) => PhotoItem.fromJson((e as Map).cast<String, dynamic>()))
                .toList() ??
            const [],
        notes: (json['notes'] as List?)
                ?.map((e) => NoteItem.fromJson((e as Map).cast<String, dynamic>()))
                .toList() ??
            const [],
        videos: (json['videos'] as List?)
                ?.map((e) => VideoItem.fromJson((e as Map).cast<String, dynamic>()))
                .toList() ??
            const [],
      );

  List<String> get categories {
    final set = <String>{};
    for (final n in notes) {
      if (n.category.isNotEmpty) set.add(n.category);
    }
    return ['全部', ...set];
  }

  List<String> get albums {
    final set = <String>{};
    for (final p in photos) {
      if (p.album.isNotEmpty) set.add(p.album);
    }
    return ['全部', ...set];
  }
}
