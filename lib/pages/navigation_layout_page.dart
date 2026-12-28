import 'package:flutter/material.dart';
import '../data/navigation_layout.dart';

class NavigationLayoutPage extends StatefulWidget {
  const NavigationLayoutPage({super.key});
  @override
  State<NavigationLayoutPage> createState() => _NavigationLayoutPageState();
}

class _NavigationLayoutPageState extends State<NavigationLayoutPage> {
  late List<int> visible = List.of(NavigationLayout.instance.visible);
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('导航布局'), actions: [
    TextButton(onPressed: () => setState(() => visible = List.of(NavigationLayout.defaults)), child: const Text('恢复默认')),
    TextButton(onPressed: () async { await NavigationLayout.instance.save(visible); if (context.mounted) Navigator.pop(context); }, child: const Text('保存')),
  ]), body: ListView(children: [
    const ListTile(title: Text('拖动调整顺序'), subtitle: Text('首页和我的始终保留，其他入口可隐藏。')),
    ReorderableListView(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false, onReorder: (a, b) => setState(() {
        if (b > a) b--;
        final item = visible.removeAt(a); visible.insert(b, item);
      }), children: [for (var i = 0; i < visible.length; i++) ListTile(key: ValueKey(visible[i]),
        leading: Icon(NavigationLayout.destinations[visible[i]]!.$1), title: Text(NavigationLayout.destinations[visible[i]]!.$2),
        trailing: ReorderableDelayedDragStartListener(index: i, child: const Icon(Icons.drag_handle))) ]),
    for (final e in NavigationLayout.destinations.entries.where((e) => e.key != 0 && e.key != 5))
      SwitchListTile(title: Text(e.value.$2), value: visible.contains(e.key), onChanged: (v) => setState(() {
        if (v) { visible.insert(visible.length - 1, e.key); } else { visible.remove(e.key); }
      })),
  ]));
}
