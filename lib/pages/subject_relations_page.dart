import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/bangumi_service.dart';
import '../data/watch_preferences.dart';

class SubjectRelationsPage extends StatefulWidget {
  final String title;
  final BangumiAnime? subject;
  const SubjectRelationsPage({super.key, required this.title, this.subject});
  @override
  State<SubjectRelationsPage> createState() => _SubjectRelationsPageState();
}

class _SubjectRelationsPageState extends State<SubjectRelationsPage> {
  BangumiAnime? subject;
  List<({BangumiAnime anime, String relation})> relations = [];
  bool loading = true, error = false;
  @override
  void initState() { super.initState(); subject = widget.subject; _start(); }

  Future<void> _start() async {
    try {
      if (subject == null) {
        final hits = await BangumiService.searchSubjects(widget.title);
        if (!mounted) return;
        if (hits.isEmpty) throw StateError('未找到条目');
        final selected = await showDialog<BangumiAnime>(context: context, builder: (ctx) => AlertDialog(
          title: const Text('选择对应的 Bangumi 条目'),
          content: SizedBox(width: 360, child: ListView(shrinkWrap: true, children: [
            for (final hit in hits) ListTile(title: Text(hit.displayName), subtitle: Text(hit.name),
              onTap: () => Navigator.pop(ctx, hit)),
          ])),
        ));
        if (!mounted) return;
        if (selected == null) { setState(() => loading = false); return; }
        subject = selected;
      }
      final result = await BangumiService.relations(subject!.id);
      final prefs = await WatchPreferences.load();
      final order = (prefs['relations_' + subject!.id.toString()] as List? ?? []).whereType<int>().toList();
      result.sort((a, b) => (order.contains(a.anime.id) ? order.indexOf(a.anime.id) : order.length)
          .compareTo(order.contains(b.anime.id) ? order.indexOf(b.anime.id) : order.length));
      if (mounted) setState(() { relations = result; loading = false; error = false; });
    } catch (_) { if (mounted) setState(() { loading = false; error = true; }); }
  }

  Future<void> _reorder() async {
    final prefs = await WatchPreferences.load();
    prefs['relations_' + subject!.id.toString()] = relations.map((r) => r.anime.id).toList();
    await WatchPreferences.save(prefs);
  }

  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('作品关系'), actions: [
    if (subject != null && relations.isNotEmpty) IconButton(tooltip: '保存观看顺序', icon: const Icon(Icons.save_outlined), onPressed: () async {
      await _reorder();
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('观看顺序已保存')));
    }),
  ]), body: loading ? const Center(child: CircularProgressIndicator()) : error
    ? Center(child: TextButton(onPressed: () { setState(() { loading = true; error = false; }); _start(); }, child: const Text('加载失败，点击重试')))
    : subject == null ? const Center(child: Text('未选择条目')) : Column(children: [
      ListTile(title: Text(subject!.displayName), subtitle: const Text('关系来源 Bangumi · 长按拖动调整观看顺序')),
      Expanded(child: relations.isEmpty ? const Center(child: Text('暂无关联作品')) : ReorderableListView(
        onReorder: (oldIndex, newIndex) { setState(() {
          if (newIndex > oldIndex) newIndex--;
          final entry = relations.removeAt(oldIndex); relations.insert(newIndex, entry);
        }); },
        children: [for (final r in relations) ListTile(key: ValueKey(r.anime.id),
          leading: r.anime.imageUrl.isEmpty ? const Icon(Icons.movie_outlined) : Image.network(r.anime.imageUrl, width: 48, fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const Icon(Icons.movie_outlined)),
          title: Text(r.anime.displayName), subtitle: Text(r.relation),
          onTap: () => showDialog<void>(context: context, builder: (ctx) => AlertDialog(
            title: Text(r.anime.displayName), content: Text(r.anime.name),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
              TextButton(onPressed: () => launchUrl(Uri.https('bgm.tv', '/subject/' + r.anime.id.toString()), mode: LaunchMode.externalApplication),
                child: const Text('查看 Bangumi'))],
          )),
        )],
      )),
    ]));
}
