import 'package:flutter/material.dart';

import '../data/emby_service.dart';
import '../data/user_collections.dart';
import '../state/app_settings.dart';
import 'anime_detail_page.dart';

Future<String?> collectionNameDialog(BuildContext context, [String initial = '']) async {
  var value = initial;
  return showDialog<String>(context: context, builder: (ctx) => AlertDialog(
    title: Text(initial.isEmpty ? '创建片单' : '重命名片单'),
    content: TextFormField(initialValue: initial,
      onChanged: (v) => value = v, decoration: const InputDecoration(labelText: '片单名称')),
    actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
      FilledButton(onPressed: () { if (value.trim().isNotEmpty) Navigator.pop(ctx, value.trim()); },
        child: const Text('保存'))]));
}

Future<void> addToCollection(BuildContext context, AppSettings settings, EmbyMediaItem item) async {
  try {
    final server = settings.embyServerUrl, user = settings.embyUserId;
    final collections = await UserCollections.load(server, user);
    if (!context.mounted) return;
    final choice = await showModalBottomSheet<String>(context: context, builder: (ctx) => SafeArea(
      child: ListView(shrinkWrap: true, children: [
        const ListTile(title: Text('加入自定义片单')),
        for (final c in collections) ListTile(leading: const Icon(Icons.playlist_play),
          title: Text(c.name), onTap: () => Navigator.pop(ctx, c.id)),
        ListTile(leading: const Icon(Icons.add), title: const Text('创建片单'), onTap: () => Navigator.pop(ctx, 'new')),
      ])));
    if (choice == null || !context.mounted) return;
    var id = choice;
    if (choice == 'new') {
      final name = await collectionNameDialog(context);
      if (name == null) return;
      final c = UserCollections.create(name);
      collections.add(c);
      await UserCollections.save(server, user, collections);
      id = c.id;
    }
    await UserCollections.add(server, user, id, item.id, item.displayTitle);
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已加入片单')));
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('保存片单失败')));
  }
}

class UserCollectionsPage extends StatefulWidget {
  final AppSettings settings;
  const UserCollectionsPage({super.key, required this.settings});
  @override
  State<UserCollectionsPage> createState() => _UserCollectionsPageState();
}

class _UserCollectionsPageState extends State<UserCollectionsPage> {
  List<UserCollection> collections = [];
  String? selected;
  bool loading = true, failed = false;
  String get server => widget.settings.embyServerUrl;
  String get user => widget.settings.embyUserId;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    try {
      final data = await UserCollections.load(server, user);
      if (mounted) setState(() { collections = data; loading = false; failed = false; });
    } catch (_) { if (mounted) setState(() { loading = false; failed = true; }); }
  }
  Future<void> _save(List<UserCollection> next) async {
    try {
      await UserCollections.save(server, user, next);
      if (mounted) setState(() { collections = next; });
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('保存失败')));
    }
  }
  Future<void> _open(String id) async {
    final s = widget.settings;
    try {
      final item = await EmbyService.fetchItemDetail(serverUrl: server, apiKey: s.embyApiKey, userId: user, itemId: id);
      if (!mounted) return;
      if (item == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('无法获取作品详情')));
        return;
      }
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AnimeDetailPage(settings: s, initialItem: item)));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('连接服务器失败')));
    }
  }
  @override
  Widget build(BuildContext context) {
    final c = collections.where((e) => e.id == selected).firstOrNull;
    return Scaffold(appBar: AppBar(title: Text(c?.name ?? '自定义片单'), leading: c == null ? null :
      IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => setState(() => selected = null)),
      actions: [if (c == null) IconButton(tooltip: '创建片单', icon: const Icon(Icons.add), onPressed: () async {
        final name = await collectionNameDialog(context);
        if (name != null && mounted) await _save([...collections, UserCollections.create(name)]);
      })]), body: loading ? const Center(child: CircularProgressIndicator()) : failed
      ? Center(child: TextButton(onPressed: _load, child: const Text('读取失败，重试'))) : c == null
      ? ListView(children: [for (final entry in collections) ListTile(
          title: Text(entry.name), subtitle: Text('${entry.items.length} 部作品'),
          onTap: () => setState(() => selected = entry.id),
          trailing: PopupMenuButton<String>(onSelected: (v) async {
            if (v == 'rename') {
              final name = await collectionNameDialog(context, entry.name);
              if (name != null && mounted) await _save([for (final e in collections)
                e.id == entry.id ? UserCollection(e.id, name, e.items) : e]);
            } else if (v == 'delete') {
              final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
                title: const Text('删除片单？'), actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('删除'))]));
              if (yes == true && mounted) await _save(collections.where((e) => e.id != entry.id).toList());
            }
          }, itemBuilder: (_) => const [PopupMenuItem(value: 'rename', child: Text('重命名')),
            PopupMenuItem(value: 'delete', child: Text('删除'))]))])
      : ReorderableListView(onReorder: (oldIndex, newIndex) {
          if (newIndex > oldIndex) newIndex--;
          final items = c.items.entries.toList();
          items.insert(newIndex, items.removeAt(oldIndex));
          _save([for (final e in collections) e.id == c.id ? UserCollection(c.id, c.name, Map.fromEntries(items)) : e]);
        }, children: [for (final item in c.items.entries) ListTile(key: ValueKey(item.key),
          title: Text(item.value), onTap: () => _open(item.key),
          trailing: IconButton(tooltip: '移出片单', icon: const Icon(Icons.remove_circle_outline), onPressed: () {
            final items = Map<String, String>.of(c.items)..remove(item.key);
            _save([for (final e in collections) e.id == c.id ? UserCollection(c.id, c.name, items) : e]);
          }))]));
  }
}
