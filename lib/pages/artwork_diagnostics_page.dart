import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/ir_theme.dart';
import '../widgets/artwork_accent.dart';

class ArtworkDiagnosticsPage extends StatefulWidget {
  final Map<String, String> sources;
  const ArtworkDiagnosticsPage({super.key, this.sources = const {}});
  @override
  State<ArtworkDiagnosticsPage> createState() => _ArtworkDiagnosticsPageState();
}

class _ArtworkDiagnosticsPageState extends State<ArtworkDiagnosticsPage> {
  late final Map<String, String> sources = Map.of(widget.sources);
  String? selected;
  ArtworkResult? result;
  Color? overrideColor;
  int generation = 0;
  bool showGrid = false;
  final url = TextEditingController();
  @override
  void initState() {
    super.initState();
    sources.removeWhere((_, v) => v.isEmpty);
    if (sources.isNotEmpty) { selected = sources.keys.first; _load(); }
  }
  @override
  void dispose() { url.dispose(); super.dispose(); }
  Future<void> _load({bool refresh = false}) async {
    final ticket = ++generation;
    setState(() => result = null);
    final source = sources[selected] ?? '';
    final r = await ArtworkColors.load(source, refresh: refresh, automatic: true);
    final manual = await ArtworkColors.overrideColor(source);
    if (mounted && ticket == generation) setState(() { result = r; overrideColor = manual; });
  }
  void _add() {
    final value = url.text.trim();
    final uri = Uri.tryParse(value);
    if (uri == null || !['http', 'https'].contains(uri.scheme) || uri.host.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请输入有效的 HTTP 或 HTTPS 图片地址')));
      return;
    }
    setState(() { sources['自定义图片'] = value; selected = '自定义图片'; });
    _load();
  }
  String hex(Color c) => '#${(c.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  Future<void> _override(Color? c) async {
    await ArtworkColors.setOverride(sources[selected] ?? '', c);
    if (mounted) await _load();
  }
  Future<void> _customColor() async {
    var value = '';
    final chosen = await showDialog<Color>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('手动选色'),
      content: TextField(onChanged: (v) => value = v, decoration: const InputDecoration(hintText: '例如 168A94')),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
        TextButton(onPressed: () {
          final n = int.tryParse(value.replaceFirst('#', ''), radix: 16);
          if (n != null && n >= 0 && n <= 0xffffff) Navigator.pop(ctx, Color(0xff000000 | n));
        }, child: const Text('应用'))],
    ));
    if (chosen != null) await _override(chosen);
  }
  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    final palette = result?.palette;
    return Scaffold(appBar: AppBar(title: const Text('海报取色诊断')), body: ListView(
      padding: const EdgeInsets.all(LumiDesign.page), children: [
        const Text('比较不同图片来源的色板。复制报告不会包含图片地址或服务器令牌。'),
        const SizedBox(height: 16),
        TextField(controller: url, decoration: const InputDecoration(labelText: '图片地址', hintText: 'https://…')),
        Align(alignment: Alignment.centerRight, child: TextButton(onPressed: _add, child: const Text('加载图片'))),
        if (sources.isNotEmpty) Wrap(spacing: 8, children: [
          for (final name in sources.keys) ChoiceChip(label: Text(name), selected: name == selected,
            onSelected: (_) { setState(() => selected = name); _load(); }),
        ]),
        if (selected != null) ...[
          const SizedBox(height: 16),
          ClipRRect(borderRadius: BorderRadius.circular(LumiDesign.cardRadius), child: AspectRatio(aspectRatio: 16 / 9,
            child: Stack(fit: StackFit.expand, children: [
              Image.network(sources[selected]!, fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Center(child: Text('图片加载失败'))),
              if (showGrid) IgnorePointer(child: GridPaper(color: Colors.white54, interval: 32, subdivisions: 1,
                child: const SizedBox.expand())),
            ]))),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('显示采样参考网格'),
            subtitle: const Text('算法对中心区域给予较高权重，并尝试排除黑边。'),
            value: showGrid, onChanged: (v) => setState(() => showGrid = v)),
          const SizedBox(height: 16),
          Text(result == null ? '正在提取色板…' : '${result!.status} · ${result!.milliseconds} ms', style: TextStyle(color: p.ink2)),
          if (overrideColor != null) Text('当前手动颜色 · ${hex(overrideColor!)}', style: TextStyle(color: p.ink2)),
          if (palette != null) ...[
            const SizedBox(height: 12),
            Text('候选色 · 轻触可设为手动颜色', style: Theme.of(context).textTheme.titleMedium),
            Text('首选色权重占比 ${(palette.confidence * 100).toStringAsFixed(0)}%', style: TextStyle(color: p.ink2)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in palette.candidates) InkWell(onTap: () => _override(c), child: Column(children: [
                Container(width: 48, height: 40, decoration: BoxDecoration(color: c,
                  borderRadius: BorderRadius.circular(8), border: Border.all(color: p.line))),
                Text(hex(c), style: TextStyle(fontSize: 11, color: p.ink2)),
              ])),
            ]),
            const SizedBox(height: 16),
            for (final dark in [true, false]) Container(
              padding: const EdgeInsets.all(12), margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(color: palette.surface(dark), borderRadius: BorderRadius.circular(12)),
              child: Text(dark ? '深色衔接预览' : '浅色衔接预览', style: TextStyle(color: dark ? Colors.white : const Color(0xFF18191D)))),
          ],
          Wrap(spacing: 8, children: [
            TextButton(onPressed: () async { await ArtworkColors.setOverride(sources[selected]!, null); if (mounted) await _load(refresh: true); }, child: const Text('重新自动取色')),
            TextButton(onPressed: _customColor, child: const Text('输入颜色')),
            TextButton(onPressed: () async { await ArtworkColors.clear(); if (mounted) await _load(); }, child: const Text('清除色板缓存')),
            TextButton(onPressed: palette == null ? null : () async {
              final report = '$selected · ${result!.status} · ${palette.candidates.map(hex).join(', ')} · ${result!.milliseconds}ms';
              await Clipboard.setData(ClipboardData(text: report));
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('诊断报告已复制')));
            }, child: const Text('复制报告')),
          ]),
        ],
      ],
    ));
  }
}
