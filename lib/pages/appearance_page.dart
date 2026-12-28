import 'package:flutter/material.dart';

import '../state/app_settings.dart';
import '../theme/ir_theme.dart';
import 'artwork_diagnostics_page.dart';

class AppearancePage extends StatefulWidget {
  final AppSettings settings;
  const AppearancePage({super.key, required this.settings});
  @override
  State<AppearancePage> createState() => _AppearancePageState();
}

class _AppearancePageState extends State<AppearancePage> {
  Future<void> _custom() async {
    var input = Color(widget.settings.artworkColor).toARGB32().toRadixString(16).substring(2);
    final color = await showDialog<Color>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('自定义强调色'),
      content: TextFormField(initialValue: input, onChanged: (v) => input = v,
        decoration: const InputDecoration(labelText: '六位十六进制颜色')),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
        FilledButton(onPressed: () {
          final value = input.replaceFirst('#', '');
          final parsed = int.tryParse(value, radix: 16);
          if (value.length == 6 && parsed != null && parsed >= 0 && parsed <= 0xffffff) Navigator.pop(ctx, Color(0xff000000 | parsed));
        }, child: const Text('保存'))],
    ));
    if (color != null) { await widget.settings.setArtworkAppearance('custom', color: color.toARGB32()); if (mounted) setState(() {}); }
  }
  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final p = IrPalette.of(context);
    return Scaffold(appBar: AppBar(title: const Text('外观与色彩')), body: ListView(
      padding: const EdgeInsets.all(LumiDesign.page), children: [
        Text('主题模式', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        SegmentedButton<ThemeMode>(segments: const [
          ButtonSegment(value: ThemeMode.dark, label: Text('深色')),
          ButtonSegment(value: ThemeMode.light, label: Text('浅色')),
          ButtonSegment(value: ThemeMode.system, label: Text('系统')),
        ], selected: {s.themeMode}, onSelectionChanged: (v) { s.setThemeMode(v.first); setState(() {}); }),
        const SizedBox(height: 28),
        Text('海报强调色', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text('强调色只影响海报附近的装饰和衔接。正文和导航保持主题颜色。', style: TextStyle(color: p.ink2)),
        for (final mode in [('auto', '自动取色'), ('brand', '品牌色'), ('neutral', '中性色'), ('custom', '自定义')])
          RadioListTile<String>(value: mode.$1, groupValue: s.artworkMode, title: Text(mode.$2),
            onChanged: (v) async { if (v == null) return; await s.setArtworkAppearance(v); if (mounted) setState(() {}); }),
        OutlinedButton(onPressed: _custom, child: const Text('设置自定义颜色')),
        const SizedBox(height: 20),
        ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.palette_outlined),
          title: const Text('海报取色诊断'), subtitle: const Text('比较图片、候选色与深浅主题预览'),
          trailing: const Icon(Icons.chevron_right_rounded), onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const ArtworkDiagnosticsPage()))),
      ]));
  }
}
