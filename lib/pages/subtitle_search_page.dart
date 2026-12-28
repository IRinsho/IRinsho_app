import 'package:flutter/material.dart';

import '../data/subtitle_index.dart';

class SubtitleSearchPage extends StatefulWidget {
  final String itemId;
  final String title;
  const SubtitleSearchPage({super.key, required this.itemId, this.title = ''});
  @override
  State<SubtitleSearchPage> createState() => _SubtitleSearchPageState();
}

class _SubtitleSearchPageState extends State<SubtitleSearchPage> {
  List<SubtitleCue> cues = [];
  String query = '';
  bool loading = true;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    try {
      final result = await SubtitleIndex.load(widget.itemId);
      if (mounted) setState(() { cues = result; loading = false; });
    } catch (_) { if (mounted) setState(() => loading = false); }
  }
  Future<void> _import() async {
    try {
      final result = await SubtitleIndex.importFile(widget.itemId, title: widget.title);
      if (result != null && mounted) setState(() => cues = result);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('导入失败，请选择 5 MB 内的 UTF-8 SRT 或 WebVTT 文件')));
    }
  }
  @override
  Widget build(BuildContext context) {
    final hits = query.isEmpty ? <SubtitleCue>[] : cues.where((c) => c.text.toLowerCase().contains(query.toLowerCase())).take(300).toList();
    return Scaffold(appBar: AppBar(title: const Text('字幕片段搜索'), actions: [
      IconButton(tooltip: '导入字幕', onPressed: _import, icon: const Icon(Icons.file_open_outlined)),
    ]), body: Column(children: [
      Padding(padding: const EdgeInsets.all(16), child: TextField(decoration: const InputDecoration(
        hintText: '搜索本地字幕台词', prefixIcon: Icon(Icons.search), border: OutlineInputBorder()),
        onChanged: (v) => setState(() => query = v.trim()))),
      Expanded(child: loading ? const Center(child: CircularProgressIndicator()) : cues.isEmpty
        ? Center(child: FilledButton.icon(onPressed: _import, icon: const Icon(Icons.file_open_outlined), label: const Text('导入 SRT / WebVTT')))
        : query.isEmpty ? const Center(child: Text('输入台词关键词')) : hits.isEmpty ? const Center(child: Text('没有匹配片段'))
        : ListView.builder(itemCount: hits.length, itemBuilder: (_, i) {
          final cue = hits[i];
          return ListTile(title: Text(cue.text), subtitle: Text(cue.start.toString().split('.').first),
            onTap: () => Navigator.pop(context, cue.start));
        })),
    ]));
  }
}
