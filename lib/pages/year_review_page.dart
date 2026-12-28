import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../data/local_documents.dart';
import '../data/viewing_store.dart';

class YearReviewPage extends StatefulWidget {
  const YearReviewPage({super.key});
  @override
  State<YearReviewPage> createState() => _YearReviewPageState();
}

class _YearReviewPageState extends State<YearReviewPage> {
  final boundary = GlobalKey();
  int year = DateTime.now().year, page = 0;
  bool private = true, saving = false;

  Future<void> _save() async {
    setState(() => saving = true);
    try {
      final object = boundary.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (object == null) return;
      final image = await object.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) throw StateError('编码失败');
      final Uint8List bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      await LocalDocuments.save(bytes, name: 'LumiArk-$year-回顾-${page + 1}.png', mime: 'image/png');
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('保存失败，请重试')));
    } finally { if (mounted) setState(() => saving = false); }
  }

  @override
  Widget build(BuildContext context) {
    final store = ViewingStore.instance;
    final stats = store.stats.where((s) => s.day.startsWith('$year-')).toList();
    final entries = store.entries.where((e) => e.createdAt.year == year).toList();
    final seconds = stats.fold<int>(0, (n, s) => n + s.seconds);
    final days = stats.map((s) => s.day).toSet();
    final ranking = <String, int>{};
    for (final s in stats) {
      final title = s.series.isEmpty ? s.title : s.series;
      ranking[title] = (ranking[title] ?? 0) + s.seconds;
    }
    final top = ranking.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final years = {DateTime.now().year, year, ...store.stats.map((s) => int.tryParse(s.day.split('-').first)).whereType<int>(), ...store.entries.map((e) => e.createdAt.year)}.toList()..sort((a, b) => b.compareTo(a));
    final titles = ['观影时光', '常看的作品', '珍藏瞬间', '观影手账'];
    final lines = <List<String>>[
      ['${(seconds / 3600).toStringAsFixed(1)} 小时', '${days.length} 个观影日', '${ranking.length} 部作品'],
      if (private) ['作品名称已隐藏'] else [for (final e in top.take(5)) '${e.key} · ${(e.value / 60).round()} 分钟'],
      ['${entries.where((e) => e.kind == 'bookmark').length} 个镜头书签', if (!private) for (final e in entries.where((e) => e.kind == 'bookmark').take(4)) e.title],
      ['${entries.where((e) => e.kind == 'journal').length} 篇手账', if (!private) for (final e in entries.where((e) => e.kind == 'journal').take(4)) e.title],
    ];
    return Scaffold(appBar: AppBar(title: const Text('私人年度回顾'), actions: [
      DropdownButton<int>(value: year, items: [for (final y in years) DropdownMenuItem(value: y, child: Text('$y'))], onChanged: (v) => setState(() { year = v ?? year; page = 0; })),
      IconButton(tooltip: '保存当前页', onPressed: saving ? null : _save, icon: const Icon(Icons.download_rounded)),
    ]), body: Column(children: [
      Expanded(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: Padding(
        padding: const EdgeInsets.all(16), child: RepaintBoundary(key: boundary, child: Material(
          color: const Color(0xFF171A35), borderRadius: BorderRadius.circular(24), clipBehavior: Clip.antiAlias,
          child: PageView(onPageChanged: (i) => setState(() => page = i), children: [
            for (var i = 0; i < titles.length; i++) Container(decoration: const BoxDecoration(gradient: LinearGradient(
              begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF40366B), Color(0xFF171A35), Color(0xFF102B38)])),
              padding: const EdgeInsets.all(28), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('LUMIARK  ·  $year', style: const TextStyle(color: Colors.white70, letterSpacing: 2)),
                const Spacer(), Text(titles[i], style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.bold)),
                const SizedBox(height: 20), for (final line in lines[i]) Padding(padding: const EdgeInsets.only(bottom: 8),
                  child: Text(line, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 18))),
                const Spacer(), Text('${i + 1} / 4', style: const TextStyle(color: Colors.white70)),
              ])),
          ])),
        )),
      ))),
      SwitchListTile(title: const Text('隐藏作品名称和手账内容'), value: private, onChanged: (v) => setState(() => private = v)),
      Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: Text('第 ${page + 1} 页。统计来自本机内置播放器前台记录，原生 HDR 播放可能不计入。', style: Theme.of(context).textTheme.bodySmall)),
    ]));
  }
}
