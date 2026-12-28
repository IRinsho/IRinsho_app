import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../data/local_documents.dart';
import '../data/viewing_store.dart';

class FrameAlbumPage extends StatefulWidget {
  const FrameAlbumPage({super.key});
  @override
  State<FrameAlbumPage> createState() => _FrameAlbumPageState();
}

class _FrameAlbumPageState extends State<FrameAlbumPage> {
  final store = ViewingStore.instance;
  String? series;
  int layout = 0;
  bool selecting = false, busy = false;
  final selected = <String>{};

  void _open(ViewingEntry entry) {
    if (selecting) { setState(() { if (!selected.remove(entry.id)) selected.add(entry.id); }); return; }
    showDialog<void>(context: context, builder: (ctx) => Dialog(child: SingleChildScrollView(child: Column(
      mainAxisSize: MainAxisSize.min, children: [
        if (entry.imagePath.isNotEmpty) InteractiveViewer(child: Image.file(File(entry.imagePath),
          errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined))),
        Padding(padding: const EdgeInsets.all(14), child: Text('${entry.title} · ${_time(entry.positionMs)}\n${entry.note}')),
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
      ],
    ))));
  }

  String _time(int ms) => '${(ms ~/ 60000).toString().padLeft(2, '0')}:${(ms ~/ 1000 % 60).toString().padLeft(2, '0')}';

  Widget _tile(ViewingEntry e, double height) => GestureDetector(onTap: () => _open(e),
    onLongPress: () => setState(() { selecting = true; selected.add(e.id); }),
    child: Card(clipBehavior: Clip.antiAlias, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Stack(children: [
        SizedBox(height: height, width: double.infinity, child: e.imagePath.isEmpty
          ? const ColoredBox(color: Color(0xFF282C40), child: Center(child: Icon(Icons.image_not_supported_outlined, color: Colors.white70)))
          : Image.file(File(e.imagePath), fit: BoxFit.cover, cacheWidth: 650,
              errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined))),
        if (selecting) Positioned(top: 6, right: 6, child: Icon(selected.contains(e.id) ? Icons.check_circle : Icons.circle_outlined,
          color: selected.contains(e.id) ? Colors.lightGreenAccent : Colors.white)),
      ]),
      Padding(padding: const EdgeInsets.all(8), child: Text('${_time(e.positionMs)} · ${e.title}', maxLines: 2, overflow: TextOverflow.ellipsis)),
    ])));

  Future<void> _reorder(List<ViewingEntry> entries) async {
    final ordered = List<ViewingEntry>.of(entries);
    await showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, update) => SafeArea(child: SizedBox(height: MediaQuery.sizeOf(ctx).height * .65,
        child: Column(children: [const Text('拖动调整顺序'), Expanded(child: ReorderableListView.builder(
          itemCount: ordered.length, itemBuilder: (_, i) => ListTile(key: ValueKey(ordered[i].id),
            title: Text(ordered[i].title), subtitle: Text(_time(ordered[i].positionMs))),
          onReorder: (oldIndex, newIndex) => update(() {
            if (newIndex > oldIndex) newIndex--;
            final item = ordered.removeAt(oldIndex); ordered.insert(newIndex, item);
          }),
        )), FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('完成'))],
        ),
      ))));
    await store.reorderBookmarks(ordered.map((e) => e.id).toList());
  }

  Future<void> _export(List<ViewingEntry> entries) async {
    final chosen = entries.where((e) => selected.contains(e.id)).take(12).toList();
    if (chosen.isEmpty) return;
    var notes = false;
    final title = TextEditingController(text: 'LumiArk · 画面收藏册');
    final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, update) => AlertDialog(
      title: const Text('导出收藏长图'), content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('已选 ${chosen.length} 张，布局 ${['分镜', '网格', '胶片'][layout]}。每次最多导出 12 张。'),
        TextField(controller: title, decoration: const InputDecoration(labelText: '长图标题')),
        CheckboxListTile(value: notes, onChanged: (v) => update(() => notes = v ?? false), title: const Text('包含备注')),
      ]), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('预览'))],
    )));
    final caption = title.text.trim();
    title.dispose();
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    try {
      final bytes = await renderFrameAlbum(chosen, includeNotes: notes, layout: layout, title: caption);
      if (!mounted) return;
      final save = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('长图预览'), content: SizedBox(width: 360, height: 420,
          child: InteractiveViewer(minScale: 1, maxScale: 4, child: Image.memory(bytes, fit: BoxFit.contain))),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('返回')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('保存'))],
      ));
      if (save != true) return;
      await LocalDocuments.save(bytes, name: 'LumiArk-收藏册-${DateTime.now().millisecondsSinceEpoch}.png', mime: 'image/png');
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('导出失败，请重试')));
    } finally { if (mounted) setState(() => busy = false); }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: store, builder: (_, __) {
    final all = store.entries.where((e) => e.kind == 'bookmark').toList();
    final names = all.map((e) => e.series).where((s) => s.isNotEmpty).toSet().toList()..sort();
    final entries = all.where((e) => series == null || e.series == series).toList();
    return Scaffold(appBar: AppBar(title: const Text('画面收藏册'), actions: [
      IconButton(tooltip: selecting ? '退出选择' : '选择画面', icon: Icon(selecting ? Icons.close : Icons.checklist_rounded),
        onPressed: () => setState(() { selecting = !selecting; selected.clear(); })),
      if (selecting) IconButton(tooltip: '导出长图', onPressed: busy ? null : () => _export(all), icon: const Icon(Icons.download_rounded)),
      if (!selecting) IconButton(tooltip: '调整顺序', onPressed: entries.isEmpty ? null : () => _reorder(entries), icon: const Icon(Icons.reorder_rounded)),
    ]), body: Column(children: [
      SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(children: [
        DropdownButton<String>(value: series, hint: const Text('全部作品'), items: [
          const DropdownMenuItem<String>(value: null, child: Text('全部作品')),
          for (final name in names) DropdownMenuItem(value: name, child: Text(name)),
        ], onChanged: (v) => setState(() { series = v; selected.clear(); })),
        const SizedBox(width: 12),
        for (var i = 0; i < 3; i++) Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(
          label: Text(['分镜', '网格', '胶片'][i]), selected: layout == i, onSelected: (_) => setState(() => layout = i))),
      ]))),
      if (busy) const LinearProgressIndicator(),
      Expanded(child: entries.isEmpty ? const Center(child: Text('播放时保存镜头书签，画面会出现在这里。'))
        : layout == 2 ? PageView.builder(itemCount: entries.length, itemBuilder: (_, i) => Center(child: _tile(entries[i], 230)))
        : layout == 1 ? GridView.builder(padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 260, childAspectRatio: 1.15),
            itemCount: entries.length, itemBuilder: (_, i) => _tile(entries[i], 100))
        : ListView.builder(padding: const EdgeInsets.all(12), itemCount: (entries.length / 3).ceil(), itemBuilder: (_, row) {
            final i = row * 3;
            return Column(children: [if (i < entries.length) _tile(entries[i], 180),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (i + 1 < entries.length) Expanded(child: _tile(entries[i + 1], 100)),
                if (i + 2 < entries.length) Expanded(child: _tile(entries[i + 2], 130)),
              ])]);
          })),
      if (selecting) Padding(padding: const EdgeInsets.all(12), child: FilledButton.icon(
        onPressed: busy || selected.isEmpty ? null : () => _export(all), icon: const Icon(Icons.download_rounded),
        label: Text('导出所选 ${selected.length} 张'))),
    ]));
  });
}

Future<Uint8List> renderFrameAlbum(List<ViewingEntry> entries, {required bool includeNotes, required int layout, String title = 'LumiArk · 画面收藏册'}) async {
  const width = 1080.0, margin = 28.0, gap = 14.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final paint = Paint()..color = const Color(0xFF111523);
  final rects = <Rect>[];
  var y = 100.0;
  for (var i = 0; i < entries.length; i++) {
    final wide = layout == 2 || (layout == 0 && i % 3 == 0);
    final w = wide ? width - margin * 2 : (width - margin * 2 - gap) / 2;
    final h = w * 9 / 16;
    final second = !wide && (layout == 1 ? i % 2 == 1 : i % 3 == 2);
    rects.add(Rect.fromLTWH(second ? margin + w + gap : margin, y, w, h));
    if (wide || second || i == entries.length - 1) y += h + (includeNotes ? 90 : 52) + gap;
  }
  canvas.drawRect(Rect.fromLTWH(0, 0, width, y + margin), paint);
  void label(String text, Offset offset, double size, double maxWidth) {
    final painter = TextPainter(text: TextSpan(text: text, style: TextStyle(color: Colors.white, fontSize: size)),
      textDirection: TextDirection.ltr, maxLines: 2, ellipsis: '…')..layout(maxWidth: maxWidth);
    painter.paint(canvas, offset); painter.dispose();
  }
  label(title, const Offset(margin, 28), 38, width - margin * 2);
  for (var i = 0; i < entries.length; i++) {
    final entry = entries[i], rect = rects[i];
    canvas.drawRect(rect, Paint()..color = const Color(0xFF30364B));
    if (entry.imagePath.isNotEmpty) {
      try {
        final bytes = await File(entry.imagePath).readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes, targetWidth: 1080, allowUpscaling: false);
        final image = (await codec.getNextFrame()).image;
        final source = Size(image.width.toDouble(), image.height.toDouble());
        final fitted = applyBoxFit(BoxFit.contain, source, rect.size);
        canvas.drawImageRect(image, Alignment.center.inscribe(fitted.source, Offset.zero & source),
          Alignment.center.inscribe(fitted.destination, rect), Paint()..filterQuality = FilterQuality.medium);
        image.dispose(); codec.dispose();
      } catch (_) {}
    }
    label('${entry.title} · ${viewingDay(entry.createdAt)}', Offset(rect.left, rect.bottom + 6), 22, rect.width);
    if (includeNotes && entry.note.isNotEmpty) label(entry.note, Offset(rect.left, rect.bottom + 36), 18, rect.width);
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(width.toInt(), (y + margin).ceil());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose(); picture.dispose();
  if (data == null) throw StateError('PNG 编码失败');
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}
