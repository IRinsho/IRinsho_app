import 'package:flutter/material.dart';

import '../data/bangumi_service.dart';
import '../data/emby_service.dart';
import '../data/watch_preferences.dart';
import '../state/app_settings.dart';
import 'subject_relations_page.dart';

class WatchCalendarPage extends StatefulWidget {
  final AppSettings settings;
  final List<EmbyMediaItem> library;
  const WatchCalendarPage({super.key, required this.settings, this.library = const []});
  @override
  State<WatchCalendarPage> createState() => _WatchCalendarPageState();
}

class _WatchCalendarPageState extends State<WatchCalendarPage> {
  int day = DateTime.now().weekday;
  List<BangumiDay> days = [];
  Map<int, int> watched = {};
  Map<String, dynamic> prefs = {};
  final counts = <int, int>{};
  bool loading = true, error = false, followedOnly = false;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    setState(() { loading = true; error = false; });
    try {
      final result = await Future.wait<dynamic>([BangumiService.fetchCalendar(), BangumiService.loadWatchedMap(), WatchPreferences.load()]);
      if (mounted) setState(() { days = result[0] as List<BangumiDay>; watched = result[1] as Map<int, int>;
        prefs = result[2] as Map<String, dynamic>; loading = false; });
    } catch (_) { if (mounted) setState(() { loading = false; error = true; }); }
  }
  String _key(String key, int id) => key + '_' + id.toString();
  bool _followed(BangumiAnime a) => prefs[_key('follow', a.id)] as bool? ?? ((watched[a.id] ?? 0) > 0);
  Future<void> _save() async { await WatchPreferences.save(prefs); if (mounted) setState(() {}); }
  EmbyMediaItem? _match(BangumiAnime a) {
    final id = prefs[_key('emby', a.id)];
    if (id != null) return widget.library.where((e) => e.id == id).firstOrNull;
    final hits = widget.library.where((e) => e.name == a.name || (a.nameCn.isNotEmpty && e.name == a.nameCn)).toList();
    return hits.length == 1 ? hits.first : null;
  }
  Future<void> _progress(BangumiAnime a) async {
    final match = _match(a), s = widget.settings;
    if (match == null || !s.hasEmbyConfig) return;
    try {
      if (match.isSeries) {
        final eps = await EmbyService.fetchEpisodes(serverUrl: s.embyServerUrl, apiKey: s.embyApiKey, userId: s.embyUserId, seriesId: match.id);
        if (mounted) setState(() => counts[a.id] = eps.where((e) => !e.played).length);
      } else if (mounted) { setState(() => counts[a.id] = match.played ? 0 : 1); }
    } catch (_) {}
  }
  Future<void> _matchManually(BangumiAnime a) async {
    final item = await showDialog<EmbyMediaItem>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('选择 Emby 作品'), content: SizedBox(width: 360, child: ListView(shrinkWrap: true, children: [
        for (final e in widget.library) ListTile(title: Text(e.name), onTap: () => Navigator.pop(ctx, e)),
      ])),
    ));
    if (item != null && mounted) { prefs[_key('emby', a.id)] = item.id; counts.remove(a.id); await _save(); await _progress(a); }
  }
  Future<void> _reminder(BangumiAnime a) async {
    final key = _key('reminder', a.id);
    if (prefs[key] != null) {
      try { await WatchPreferences.cancel(a.id); prefs.remove(key); await _save(); }
      catch (_) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('取消提醒失败'))); }
      return;
    }
    final time = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 20, minute: 0));
    if (time == null || !mounted) return;
    final zone = await showDialog<String>(context: context, builder: (ctx) => SimpleDialog(title: const Text('提醒时区'), children: [
      for (final z in ['设备本地时区', 'Asia/Shanghai', 'Asia/Tokyo']) SimpleDialogOption(onPressed: () => Navigator.pop(ctx, z), child: Text(z)),
    ]));
    if (zone == null || !mounted) return;
    try {
      final ok = await WatchPreferences.remind(a.id, a.displayName, day, time.hour, time.minute, zone);
      if (ok) { prefs[key] = {'hour': time.hour, 'minute': time.minute, 'zone': zone}; await _save(); }
      else if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('通知权限未开启，无法设置提醒')));
    } catch (_) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('设置提醒失败'))); }
  }
  @override
  Widget build(BuildContext context) {
    final items = days.where((d) => d.weekdayId == day).expand((d) => d.items)
      .where((a) => !followedOnly || _followed(a)).toList();
    return Scaffold(appBar: AppBar(title: const Text('追番日历'), actions: [
      IconButton(tooltip: '刷新', onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
    ]), body: Column(children: [
      SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.all(12), child: Row(children: [
        for (var i = 1; i <= 7; i++) Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(
          label: Text(i == DateTime.now().weekday ? '今天' : '周' + '一二三四五六日'[i - 1]),
          selected: day == i, onSelected: (_) => setState(() => day = i))),
      ])),
      SwitchListTile(title: const Text('只看已追'), subtitle: const Text('本机追番状态 · 放送来源 Bangumi'), value: followedOnly,
        onChanged: (v) => setState(() => followedOnly = v)),
      Expanded(child: loading ? const Center(child: CircularProgressIndicator()) : error
        ? Center(child: TextButton(onPressed: _load, child: const Text('加载失败，重试')))
        : items.isEmpty ? const Center(child: Text('当天暂无匹配的放送条目'))
        : ListView.builder(itemCount: items.length, itemBuilder: (_, i) {
          final a = items[i], match = _match(a), reminder = prefs[_key('reminder', a.id)] != null;
          final followed = _followed(a);
          return ExpansionTile(leading: a.imageUrl.isEmpty ? const Icon(Icons.movie_outlined) : Image.network(a.imageUrl, width: 42, fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const Icon(Icons.movie_outlined)),
            title: Text(a.displayName), subtitle: Text(counts.containsKey(a.id) ? 'Emby 待看 ' + counts[a.id].toString() + ' 集'
              : match == null ? '未匹配 Emby · Bangumi' : '已匹配 Emby · 展开查询进度'),
            onExpansionChanged: (open) { if (open && !counts.containsKey(a.id)) _progress(a); },
            children: [Wrap(spacing: 4, children: [
              TextButton(onPressed: () async { prefs[_key('follow', a.id)] = !followed;
                await _save(); }, child: Text(followed ? '取消追番' : '加入追番')),
              TextButton(onPressed: () => _matchManually(a), child: const Text('匹配作品')),
              TextButton(onPressed: () => _reminder(a), child: Text(reminder ? '取消提醒' : '每周提醒')),
              TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) =>
                SubjectRelationsPage(title: a.displayName, subject: a))), child: const Text('作品关系')),
            ])],
          );
        })),
    ]));
  }
}
