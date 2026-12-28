import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/archive_models.dart';
import '../data/api_client.dart';
import '../data/bangumi_service.dart';
import '../data/custom_source_service.dart';
import '../data/emby_service.dart';
import '../data/subtitle_index.dart';
import '../data/viewing_store.dart';
import '../state/app_settings.dart';
import 'anime_detail_page.dart';
import 'notes_page.dart';
import 'player_page.dart';
import 'viewing_space_page.dart';

class GlobalSearchPage extends StatefulWidget {
  final AppSettings settings;
  final ArchiveData? archive;
  const GlobalSearchPage({super.key, required this.settings, this.archive});
  @override
  State<GlobalSearchPage> createState() => _GlobalSearchPageState();
}

class _GlobalSearchPageState extends State<GlobalSearchPage> {
  final controller = TextEditingController();
  Timer? timer;
  String query = '';
  int category = 0, generation = 0;
  bool busy = false;
  RequestScope? scope;
  final Map<String, String> sourceStates = {};
  List<EmbyMediaItem> works = [];
  List<EmbyPerson> people = [];
  List<BangumiAnime> bgm = [];
  List<({String id, String title, SubtitleCue cue})> cues = [];
  @override
  void dispose() { timer?.cancel(); scope?.close(); controller.dispose(); super.dispose(); }

  void _change(String value) {
    timer?.cancel();
    scope?.close();
    scope = null;
    final q = value.trim(), ticket = ++generation;
    setState(() { query = q; busy = q.isNotEmpty; works = []; people = []; bgm = []; cues = []; sourceStates.clear(); });
    if (q.isNotEmpty && !CustomSourceService.isDirectStreamUrl(q)) {
      timer = Timer(const Duration(milliseconds: 500), () => _search(q, ticket));
    } else if (busy) { setState(() => busy = false); }
  }
  Future<void> _search(String q, int ticket) async {
    final s = widget.settings;
    final request = RequestScope();
    scope = request;
    final tasks = <Future<void>>[];
    bool current() => mounted && ticket == generation;
    void add<T>(String name, Future<T> Function() fetch, void Function(T) apply) {
      sourceStates[name] = '搜索中';
      tasks.add(() async {
        try {
          final result = await fetch();
          if (current()) setState(() { apply(result); sourceStates[name] = '完成'; });
        } catch (_) {
          if (current()) setState(() => sourceStates[name] = '失败');
        }
      }());
    }
    bool includes(int n) => category == 0 || category == n;
    if (includes(1)) add('Bangumi', () => BangumiService.searchSubjects(q, client: request.client), (v) => bgm = v);
    if (includes(3)) add('字幕', () => SubtitleIndex.searchAll(q), (v) => cues = v);
    if (s.hasEmbyConfig && includes(1)) add('Emby 作品', () => EmbyService.fetchLibrary(
      serverUrl: s.embyServerUrl, apiKey: s.embyApiKey, userId: s.embyUserId,
      animeOnly: false, searchTerm: q, client: request.client), (v) => works = v);
    if (s.hasEmbyConfig && includes(2)) add('Emby 人物', () => EmbyService.searchPeople(
      serverUrl: s.embyServerUrl, apiKey: s.embyApiKey, userId: s.embyUserId,
      query: q, client: request.client), (v) => people = v);
    if (current()) setState(() {});
    await Future.wait(tasks);
    request.close();
    if (identical(scope, request)) scope = null;
    if (current()) setState(() => busy = false);
    if (mounted && ticket == generation) setState(() => busy = false);
  }
  void _detail(EmbyMediaItem item) => Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => AnimeDetailPage(settings: widget.settings, initialItem: item)));
  void _play(String id, String title, Duration start) {
    final s = widget.settings;
    final entry = ViewingStore.instance.entries.where((e) => e.itemId == id && e.directUrl.isNotEmpty).firstOrNull;
    if (entry == null && (!s.hasEmbyConfig || id.startsWith('direct_'))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('无法定位原始片源，请从原播放器打开')));
      return;
    }
    final url = entry?.directUrl ?? EmbyService.streamUrl(serverUrl: s.embyServerUrl, apiKey: s.embyApiKey, itemId: id);
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PlayerPage(itemId: id, title: title,
      streamUrl: url, initialPositionTicks: start.inMicroseconds * 10, preferInitialPosition: true, settings: s)));
  }
  void _person(EmbyPerson person) {
    final s = widget.settings;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _PersonCreditsPage(person: person,
      future: EmbyService.personCredits(serverUrl: s.embyServerUrl, apiKey: s.embyApiKey, userId: s.embyUserId, personId: person.id),
      onSelect: _detail)));
  }
  @override
  Widget build(BuildContext context) {
    bool show(int n) => category == 0 || category == n;
    bool matches(String s) => query.isNotEmpty && s.toLowerCase().contains(query.toLowerCase());
    final notes = widget.archive?.notes.where((n) => matches(n.title) || n.tags.any(matches)).toList() ?? [];
    final records = ViewingStore.instance.entries.where((e) => matches(e.title) || matches(e.series) || matches(e.note)).toList();
    final rows = <Widget>[];
    void heading(String label) => rows.add(Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(label, style: Theme.of(context).textTheme.titleMedium)));
    if (show(1) && (works.isNotEmpty || bgm.isNotEmpty)) {
      heading('作品');
      for (final w in works) rows.add(ListTile(leading: const Icon(Icons.movie_outlined), title: Text(w.displayTitle),
        subtitle: const Text('Emby'), onTap: () => _detail(w)));
      for (final b in bgm.where((b) => !works.any((w) => w.name == b.displayName || w.name == b.name))) {
        rows.add(ListTile(leading: const Icon(Icons.live_tv_outlined), title: Text(b.displayName), subtitle: Text(b.name + ' · Bangumi'),
          onTap: () => showDialog<void>(context: context, builder: (ctx) => AlertDialog(title: Text(b.displayName),
            content: SingleChildScrollView(child: Text(b.summary.isEmpty ? b.name : b.summary)),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
              TextButton(onPressed: () => launchUrl(Uri.https('bgm.tv', '/subject/' + b.id.toString()), mode: LaunchMode.externalApplication),
                child: const Text('查看 Bangumi'))]))));
      }
    }
    if (show(2) && people.isNotEmpty) {
      heading('演职人员');
      for (final p in people) rows.add(ListTile(leading: const Icon(Icons.person_outline), title: Text(p.name), onTap: () => _person(p)));
    }
    if (show(3) && cues.isNotEmpty) {
      heading('字幕片段');
      for (final c in cues) rows.add(ListTile(leading: const Icon(Icons.subtitles_outlined), title: Text(c.cue.text),
        subtitle: Text(c.title + ' · ' + c.cue.start.toString().split('.').first), onTap: () => _play(c.id, c.title, c.cue.start)));
    }
    if (show(4) && (notes.isNotEmpty || records.isNotEmpty)) {
      heading('手账与笔记');
      for (final n in notes) rows.add(ListTile(leading: const Icon(Icons.article_outlined), title: Text(n.title),
        subtitle: Text(n.category), onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => NoteDetailPage(note: n, settings: widget.settings)))));
      for (final e in records) rows.add(ListTile(leading: Icon(e.kind == 'bookmark' ? Icons.bookmark_outline : Icons.edit_note_rounded),
        title: Text(e.title), subtitle: Text(e.note.isEmpty ? e.series : e.note), onTap: () {
          if (widget.archive != null) Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) =>
            ViewingSpacePage(archive: widget.archive!, settings: widget.settings, initialTab: e.kind == 'bookmark' ? 1 : 0, initialEntryId: e.id)));
        }));
    }
    final direct = CustomSourceService.isDirectStreamUrl(query);
    return Scaffold(appBar: AppBar(title: const Text('全局搜索')), body: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: TextField(controller: controller, autofocus: true,
        onChanged: _change, decoration: InputDecoration(hintText: '作品、演员、字幕、手账或视频直链',
          prefixIcon: const Icon(Icons.search), suffixIcon: IconButton(icon: const Icon(Icons.clear), onPressed: () { controller.clear(); _change(''); })))),
      SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(children: [
        for (var i = 0; i < 5; i++) Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(
          label: Text(['全部', '作品', '人物', '字幕', '手账'][i]), selected: category == i, onSelected: (_) {
            setState(() => category = i); _change(query);
          })),
      ])),
      if (sourceStates.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Wrap(spacing: 12, runSpacing: 4, children: [
          for (final entry in sourceStates.entries) Text('${entry.key} · ${entry.value}',
            style: TextStyle(color: entry.value == '失败' ? Theme.of(context).colorScheme.error : null, fontSize: 12)),
          if (sourceStates.containsValue('失败')) TextButton(onPressed: () => _change(query), child: const Text('重试')),
        ])),
      if (busy) const LinearProgressIndicator(),
      Expanded(child: direct ? Center(child: FilledButton.icon(icon: const Icon(Icons.play_arrow), label: const Text('播放直链'),
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PlayerPage(
          itemId: 'direct_' + query.hashCode.toString(), title: '直链视频', streamUrl: query, settings: widget.settings)))))
        : rows.isEmpty ? Center(child: Text(query.isEmpty ? '输入关键词开始搜索' : busy ? '正在搜索…' : '没有匹配结果'))
        : ListView(children: rows)),
    ]));
  }
}

class _PersonCreditsPage extends StatelessWidget {
  final EmbyPerson person;
  final Future<List<EmbyMediaItem>> future;
  final ValueChanged<EmbyMediaItem> onSelect;
  const _PersonCreditsPage({required this.person, required this.future, required this.onSelect});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(person.name)), body: FutureBuilder<List<EmbyMediaItem>>(
    future: future, builder: (_, snap) => snap.hasError ? const Center(child: Text('获取作品失败'))
      : !snap.hasData ? const Center(child: CircularProgressIndicator()) : ListView(children: [
        for (final item in snap.data!) ListTile(title: Text(item.displayTitle), subtitle: Text(item.type), onTap: () => onSelect(item)),
      ])));
}
