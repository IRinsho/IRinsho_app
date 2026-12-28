import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../data/archive_models.dart';
import '../data/emby_service.dart';
import '../data/viewing_store.dart';
import '../data/viewing_backup.dart';
import '../data/local_documents.dart';
import '../state/app_settings.dart';
import 'notes_page.dart';
import 'frame_album_page.dart';
import 'year_review_page.dart';
import 'player_page.dart';

class ViewingSpacePage extends StatefulWidget {
  final ArchiveData archive;
  final AppSettings settings;
  final int initialTab;
  final String? initialEntryId;
  const ViewingSpacePage({super.key, required this.archive, required this.settings, this.initialTab = 0, this.initialEntryId});

  @override
  State<ViewingSpacePage> createState() => _ViewingSpacePageState();
}

class _ViewingSpacePageState extends State<ViewingSpacePage> {
  final store = ViewingStore.instance;
  String? _series;
  int? _reportYear = DateTime.now().year;
  bool _backupBusy = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialEntryId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final entry = store.entries.where((e) => e.id == widget.initialEntryId).firstOrNull;
        if (entry != null) _details(entry);
      });
    }
  }

  Future<void> _backup(bool restore) async {
    if (_backupBusy) return;
    setState(() => _backupBusy = true);
    try {
      if (restore) {
        final bytes = await LocalDocuments.openJson();
        if (bytes == null || !mounted) return;
        final data = ViewingBackup.parse(bytes);
        var layout = true;
        final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, update) => AlertDialog(
          title: const Text('检查备份'), content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('包含 ' + (data['entries'] as List).length.toString() + ' 条记录、' + (data['stats'] as List).length.toString() + ' 条统计。相同记录会保留本机版本。'),
            CheckboxListTile(value: layout, onChanged: (v) => update(() => layout = v ?? false), title: const Text('恢复首页布局')),
          ]), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('合并导入'))],
        )));
        if (ok != true) return;
        await ViewingBackup.restore(data, restoreLayout: layout,
          server: widget.settings.embyServerUrl, user: widget.settings.embyUserId);
      } else {
        var direct = false;
        final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, update) => AlertDialog(
          title: const Text('导出本地备份'), content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('包含观影记录、统计、观看计划、当前服务器片单、首页布局和可用截图。截图总量超过 60 MB 时，后续截图会省略。'),
            CheckboxListTile(value: direct, onChanged: (v) => update(() => direct = v ?? false), title: const Text('包含直链地址（可能含令牌）')),
          ]), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('选择保存位置'))],
        )));
        if (ok != true) return;
        await ViewingBackup.export(includeDirectUrls: direct,
          server: widget.settings.embyServerUrl, user: widget.settings.embyUserId);
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('备份操作失败，请检查文件和可用空间')));
    } finally { if (mounted) setState(() => _backupBusy = false); }
  }

  void _play(ViewingEntry entry) {
    final s = widget.settings;
    if (entry.directUrl.isEmpty && !s.hasEmbyConfig) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请先连接原来的 Emby 服务器')));
      return;
    }
    final url = entry.directUrl.isNotEmpty ? entry.directUrl : EmbyService.streamUrl(
      serverUrl: s.embyServerUrl, apiKey: s.embyApiKey, itemId: entry.itemId);
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PlayerPage(
      itemId: entry.itemId, title: entry.title, seriesName: entry.series,
      streamUrl: url, initialPositionTicks: entry.positionMs * 10000, settings: s,
      preferInitialPosition: true,
    )));
  }

  Future<void> _remove(ViewingEntry entry) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('删除这条记录？'), content: const Text('本机保存的手账或书签将被删除。'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('删除'))],
    ));
    if (ok != true) return;
    try {
      await store.remove(entry.id);
      if (entry.imagePath.isNotEmpty) {
        final dir = await getApplicationDocumentsDirectory();
        final folder = '${dir.path}/viewing_frames${Platform.pathSeparator}';
        if (entry.imagePath.startsWith(folder) && !entry.imagePath.substring(folder.length).contains(Platform.pathSeparator)) {
          final file = File(entry.imagePath);
          if (await file.exists()) await file.delete();
        }
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('删除失败')));
    }
  }

  void _details(ViewingEntry entry) {
    showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true,
      builder: (ctx) => SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (entry.imagePath.isNotEmpty) ClipRRect(borderRadius: BorderRadius.circular(16),
            child: Image.file(File(entry.imagePath), width: double.infinity, fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const SizedBox.shrink())),
          const SizedBox(height: 12),
          Text(entry.title, style: Theme.of(ctx).textTheme.titleLarge),
          Text('${viewingDay(entry.createdAt)} · ${_time(entry.positionMs)}${entry.rating > 0 ? ' · ${entry.rating} 星' : ''}'),
          if (entry.note.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(entry.note)),
          Row(children: [
            FilledButton.icon(onPressed: () { Navigator.pop(ctx); _play(entry); }, icon: const Icon(Icons.play_arrow_rounded), label: const Text('回到播放位置')),
            const Spacer(), IconButton(tooltip: '删除记录', onPressed: () { Navigator.pop(ctx); _remove(entry); }, icon: const Icon(Icons.delete_outline_rounded)),
          ]),
        ]))));
  }

  static String _time(int ms) {
    final sec = ms ~/ 1000;
    return '${(sec ~/ 60).toString().padLeft(2, '0')}:${(sec % 60).toString().padLeft(2, '0')}';
  }

  Widget _entries(List<ViewingEntry> entries, String empty) {
    if (entries.isEmpty) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(empty, textAlign: TextAlign.center)));
    final groups = <String, List<ViewingEntry>>{};
    for (final e in entries) { (groups[viewingDay(e.createdAt)] ??= []).add(e); }
    final days = groups.keys.toList()..sort((a, b) => b.compareTo(a));
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
      for (final day in days) Card(child: ExpansionTile(key: PageStorageKey(day + empty),
        initiallyExpanded: day == days.first, title: Text(day), subtitle: Text(groups[day]!.length.toString() + ' 条记录'),
        children: [for (final e in groups[day]!) ListTile(
          leading: e.imagePath.isEmpty ? Icon(e.kind == 'journal' ? Icons.edit_note_rounded : Icons.bookmark_rounded)
              : ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.file(File(e.imagePath), width: 70,
                height: 48, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined))),
          title: Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('${viewingDay(e.createdAt)} · ${_time(e.positionMs)}${e.note.isEmpty ? '' : '\n${e.note}'}',
            maxLines: 2, overflow: TextOverflow.ellipsis), trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => _details(e),
        )],
      )),
    ]);
  }

  Widget _report(List<ViewingStat> allStats) {
    if (allStats.isEmpty) return const Center(child: Text('开始使用内置播放器后，这里会记录观看时长。'));
    final years = allStats.map((s) => int.tryParse(s.day.substring(0, 4))).whereType<int>().toSet().toList()..sort((a, b) => b.compareTo(a));
    final year = _reportYear == null || years.contains(_reportYear) ? _reportYear : null;
    final stats = year == null ? allStats : allStats.where((s) => s.day.startsWith('$year-')).toList();
    final total = stats.fold<int>(0, (sum, s) => sum + s.seconds);
    final days = stats.map((s) => s.day).toSet().length;
    final bySeries = <String, int>{};
    final byDay = <String, int>{};
    final byGenre = <String, int>{};
    for (final s in stats) {
      final name = s.series.isEmpty ? s.title : s.series;
      bySeries[name] = (bySeries[name] ?? 0) + s.seconds;
      byDay[s.day] = (byDay[s.day] ?? 0) + s.seconds;
      for (final genre in s.genres.toSet()) { byGenre[genre] = (byGenre[genre] ?? 0) + s.seconds; }
    }
    final ranking = bySeries.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final genres = byGenre.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final today = DateTime.now();
    final labels = year == null
        ? [for (var i = 6; i >= 0; i--) viewingDay(DateTime(today.year, today.month, today.day - i))]
        : [for (var i = 1; i <= 12; i++) '$year-${i.toString().padLeft(2, '0')}'];
    final values = [for (final label in labels) year == null ? (byDay[label] ?? 0)
      : byDay.entries.where((e) => e.key.startsWith(label)).fold<int>(0, (a, e) => a + e.value)];
    final peak = values.fold<int>(1, (v, n) => math.max(v, n));
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('观影报告', style: Theme.of(context).textTheme.headlineSmall),
      DropdownButton<int>(value: year ?? 0, items: [const DropdownMenuItem(value: 0, child: Text('全部年份')),
        for (final y in years) DropdownMenuItem(value: y, child: Text('$y 年'))],
        onChanged: (v) => setState(() => _reportYear = v == 0 ? null : v)),
      const SizedBox(height: 12),
      Text('${(total / 3600).toStringAsFixed(1)} 小时 · $days 个观影日'),
      const SizedBox(height: 20), Text(year == null ? '最近七天' : '每月观看时长'), const SizedBox(height: 12),
      SizedBox(height: 110, child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < labels.length; i++) Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
          Container(height: 75 * values[i] / peak + 2, margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary, borderRadius: BorderRadius.circular(5))),
          const SizedBox(height: 4), Text(year == null ? labels[i].substring(5) : '${i + 1}月', style: const TextStyle(fontSize: 9)),
        ])),
      ])),
      const SizedBox(height: 24), const Text('观看最多的作品'),
      for (final item in ranking.take(10)) ListTile(contentPadding: EdgeInsets.zero,
        title: Text(item.key), trailing: Text('${(item.value / 60).round()} 分钟')),
      if (genres.isNotEmpty) ...[
        const Text('常看类型'), const SizedBox(height: 8),
        Wrap(spacing: 8, children: [for (final genre in genres.take(5)) Chip(label: Text(genre.key))]),
      ],
      const Text('统计来自本机内置播放器的前台播放记录。', style: TextStyle(fontSize: 12)),
    ]);
  }

  Widget _graph(List<ViewingEntry> entries, List<ViewingStat> stats) {
    final names = <String>{for (final e in entries) if (e.series.isNotEmpty) e.series,
      for (final s in stats) if (s.series.isNotEmpty) s.series};
    if (names.isEmpty) return const Center(child: Text('观看作品或保存手账后，可在这里查看关联。'));
    final selected = names.contains(_series) ? _series! : names.first;
    final linked = entries.where((e) => e.series == selected).take(2).toList();
    final notes = widget.archive.notes.where((n) => n.title.contains(selected) || n.tags.contains(selected)).take(2).toList();
    final nodes = <({String label, IconData icon, VoidCallback open})>[
      for (final e in linked) (label: e.kind == 'journal' ? '观影手账' : '镜头书签', icon: e.kind == 'journal' ? Icons.edit_note_rounded : Icons.bookmark_rounded, open: () => _details(e)),
      for (final n in notes) (label: n.title, icon: Icons.article_rounded, open: () => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => NoteDetailPage(note: n, settings: widget.settings)))),
    ];
    return ListView(padding: const EdgeInsets.all(20), children: [
      DropdownButton<String>(value: selected, isExpanded: true, items: [for (final name in names) DropdownMenuItem(value: name, child: Text(name, overflow: TextOverflow.ellipsis))],
        onChanged: (v) => setState(() => _series = v)),
      const SizedBox(height: 12),
      LayoutBuilder(builder: (_, box) {
        final size = Size(box.maxWidth, 300);
        final points = [for (var i = 0; i < nodes.length; i++) Offset(size.width / 2 + (size.width / 2 - 48) * math.cos(2 * math.pi * i / nodes.length),
          size.height / 2 + 110 * math.sin(2 * math.pi * i / nodes.length))];
        return SizedBox(height: size.height, child: Stack(children: [
          Positioned.fill(child: CustomPaint(painter: _LinksPainter(points, Theme.of(context).colorScheme.primary))),
          Align(alignment: Alignment.center, child: Container(width: 100, padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.primaryContainer, borderRadius: BorderRadius.circular(16)),
            child: Text(selected, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis))),
          for (var i = 0; i < nodes.length; i++) Positioned(left: points[i].dx - 44, top: points[i].dy - 23,
            child: SizedBox(width: 88, height: 46, child: InkWell(onTap: nodes[i].open, borderRadius: BorderRadius.circular(12),
              child: Material(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(nodes[i].icon, size: 17),
                  Text(nodes[i].label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10))]))))),
        ]));
      }),
      const Text('关联依据本机记录及笔记标题、标签中的作品名称。', style: TextStyle(fontSize: 12)),
    ]);
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(length: 4, initialIndex: widget.initialTab,
    child: Scaffold(appBar: AppBar(title: const Text('观影空间'), actions: [
      PopupMenuButton<bool>(tooltip: '备份与恢复', enabled: !_backupBusy, onSelected: _backup, itemBuilder: (_) => const [
        PopupMenuItem(value: false, child: Text('导出备份')), PopupMenuItem(value: true, child: Text('导入备份')),
      ]),
      IconButton(tooltip: '画面收藏册', icon: const Icon(Icons.photo_library_outlined), onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const FrameAlbumPage()))),
      IconButton(tooltip: '年度回顾', icon: const Icon(Icons.auto_stories_outlined), onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const YearReviewPage()))),
    ], bottom: const TabBar(isScrollable: true,
      tabs: [Tab(text: '手账'), Tab(text: '书签'), Tab(text: '报告'), Tab(text: '关联图谱')])),
      body: AnimatedBuilder(animation: store, builder: (_, __) => TabBarView(children: [
        _entries(store.entries.where((e) => e.kind == 'journal').toList(), '播放时打开设置，写下第一篇观影手账。'),
        _entries(store.entries.where((e) => e.kind == 'bookmark').toList(), '播放时点击书签，收藏精彩镜头。'),
        _report(store.stats), _graph(store.entries, store.stats),
      ]))));
}

class _LinksPainter extends CustomPainter {
  final List<Offset> points;
  final Color color;
  const _LinksPainter(this.points, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color.withValues(alpha: 0.45)..strokeWidth = 1.5;
    for (final point in points) { canvas.drawLine(size.center(Offset.zero), point, paint); }
  }
  @override
  bool shouldRepaint(covariant _LinksPainter oldDelegate) => true;
}
