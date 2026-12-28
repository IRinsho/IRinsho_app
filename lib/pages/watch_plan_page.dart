import 'package:flutter/material.dart';

import '../data/emby_service.dart';
import '../data/watch_plan.dart';
import '../state/app_settings.dart';
import 'anime_detail_page.dart';

class WatchPlanPage extends StatefulWidget {
  final AppSettings settings;
  const WatchPlanPage({super.key, required this.settings});
  @override
  State<WatchPlanPage> createState() => _WatchPlanPageState();
}

class _WatchPlanPageState extends State<WatchPlanPage> {
  List<Map<String, dynamic>> items = [];
  int minutes = 0;
  bool loading = true;
  @override
  void initState() { super.initState(); WatchPlan.load().then((v) { if (mounted) setState(() { items = v; loading = false; }); }); }
  Future<void> _open(Map<String, dynamic> entry) async {
    final s = widget.settings;
    if (!s.hasEmbyConfig) return;
    try {
      final item = await EmbyService.fetchItemDetail(serverUrl: s.embyServerUrl, apiKey: s.embyApiKey,
        userId: s.embyUserId, itemId: entry['id'].toString());
      if (!mounted || item == null) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AnimeDetailPage(settings: s, initialItem: item)));
    } catch (_) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('无法获取作品详情'))); }
  }
  @override
  Widget build(BuildContext context) {
    final visible = items.where((e) => minutes == 0 || ((e['minutes'] as num?)?.toInt() ?? 0) > 0 &&
      (e['minutes'] as num).toInt() <= minutes).toList();
    return Scaffold(appBar: AppBar(title: const Text('观看计划')), body: Column(children: [
      SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.all(12), child: Row(children: [
        for (final n in [0, 30, 60, 120]) Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(
          label: Text(n == 0 ? '全部' : '$n 分钟内'), selected: minutes == n, onSelected: (_) => setState(() => minutes = n))),
      ])),
      const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('在作品详情中加入计划，长按拖动调整优先级。未知时长仅显示在全部列表。')),
      Expanded(child: loading ? const Center(child: CircularProgressIndicator()) : visible.isEmpty
        ? const Center(child: Text('暂无符合条件的作品'))
        : ReorderableListView.builder(itemCount: visible.length, onReorder: (oldIndex, newIndex) {
            if (newIndex > oldIndex) newIndex--;
            final reordered = List<Map<String, dynamic>>.of(visible);
            final moving = reordered.removeAt(oldIndex); reordered.insert(newIndex, moving);
            setState(() { var j = 0; for (var i = 0; i < items.length; i++) {
              if (visible.contains(items[i])) items[i] = reordered[j++];
            } });
            WatchPlan.save(items);
          }, itemBuilder: (_, i) {
            final e = visible[i];
            return ListTile(key: ValueKey(e['id']), title: Text(e['title'].toString()),
              subtitle: Text((e['minutes'] as num? ?? 0) > 0 ? e['minutes'].toString() + ' 分钟' : '时长未知'),
              onTap: () => _open(e), trailing: IconButton(tooltip: '移出计划', icon: const Icon(Icons.remove_circle_outline),
                onPressed: () { setState(() => items.remove(e)); WatchPlan.save(items); }));
          })),
    ]));
  }
}
