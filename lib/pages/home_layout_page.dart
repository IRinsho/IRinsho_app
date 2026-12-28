import 'package:flutter/material.dart';

import '../data/home_layout.dart';

class HomeLayoutPage extends StatefulWidget {
  const HomeLayoutPage({super.key});
  @override
  State<HomeLayoutPage> createState() => _HomeLayoutPageState();
}

class _HomeLayoutPageState extends State<HomeLayoutPage> {
  final layout = HomeLayout.instance;
  late List<String> order = List.of(layout.order);
  late int density = layout.density;
  static const names = {'resume': '继续播放', 'daily': '每日放映厅', 'calendar': 'Bangumi 周历', 'shelves': '服务器合集'};
  Future<void> _save() async {
    await layout.update(order, density);
    if (mounted) Navigator.pop(context);
  }
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('首页布局'), actions: [
    TextButton(onPressed: () => setState(() { order = List.of(HomeLayout.defaults); density = 1; }), child: const Text('恢复默认')),
    TextButton(onPressed: _save, child: const Text('保存')),
  ]), body: ListView(children: [
    const Padding(padding: EdgeInsets.all(16), child: Text('信息密度')),
    Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: SegmentedButton<int>(
      segments: const [ButtonSegment(value: 0, label: Text('简洁')), ButtonSegment(value: 1, label: Text('标准')), ButtonSegment(value: 2, label: Text('影院'))],
      selected: {density}, onSelectionChanged: (v) => setState(() => density = v.first),
    )),
    const Padding(padding: EdgeInsets.all(16), child: Text('长按拖动首页模块')),
    ReorderableListView(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), buildDefaultDragHandles: false,
      onReorder: (oldIndex, newIndex) => setState(() {
        if (newIndex > oldIndex) newIndex--;
        final item = order.removeAt(oldIndex); order.insert(newIndex, item);
      }), children: [for (var i = 0; i < order.length; i++) ListTile(key: ValueKey(order[i]),
        title: Text(names[order[i]]!), trailing: ReorderableDelayedDragStartListener(index: i, child: const Icon(Icons.drag_handle)))])
  ]));
}
