import 'package:flutter/material.dart';

import 'data/archive_models.dart';
import 'data/archive_repo.dart';
import 'pages/atlas_page.dart';
import 'pages/home_page.dart';
import 'pages/notes_page.dart';
import 'pages/photos_page.dart';
import 'theme/ir_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const IRinshoApp());
}

class IRinshoApp extends StatelessWidget {
  const IRinshoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'IRinsho',
      debugShowCheckedModeBanner: false,
      theme: buildIrTheme(),
      home: const ArchiveShell(),
    );
  }
}

class ArchiveShell extends StatefulWidget {
  const ArchiveShell({super.key});

  @override
  State<ArchiveShell> createState() => _ArchiveShellState();
}

class _ArchiveShellState extends State<ArchiveShell> {
  final _repo = ArchiveRepo();
  ArchiveData? _data;
  int _tab = 0;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await _repo.loadLocal();
    if (!mounted) return;
    setState(() => _data = data);
  }

  Future<void> _sync() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      final fresh = await _repo.syncRemote();
      if (!mounted) return;
      setState(() => _data = fresh);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已同步：${fresh.notes.length} 篇笔记 · ${fresh.photos.length} 张图'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: IrColors.panelHover,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('同步未成功：$e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: IrColors.accentLight)),
      );
    }

    final pages = [
      HomePage(
        data: data,
        syncing: _syncing,
        onSync: _sync,
        onJumpTab: (index) => setState(() => _tab = index),
      ),
      NotesPage(data: data),
      PhotosPage(data: data),
      AtlasPage(data: data),
    ];

    return Scaffold(
      extendBody: true,
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: KeyedSubtree(key: ValueKey(_tab), child: pages[_tab]),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(18, 0, 18, 14),
        child: _CapsuleNav(
          currentIndex: _tab,
          onChanged: (i) => setState(() => _tab = i),
        ),
      ),
    );
  }
}

class _CapsuleNav extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onChanged;

  const _CapsuleNav({required this.currentIndex, required this.onChanged});

  static const _items = [
    (Icons.home_rounded, '首页'),
    (Icons.article_rounded, '笔记'),
    (Icons.photo_library_rounded, '相册'),
    (Icons.timeline_rounded, '图谱'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: const Color(0xE8101018),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: IrColors.line),
        boxShadow: const [
          BoxShadow(
            color: Color(0xB3000000),
            blurRadius: 28,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: List.generate(_items.length, (i) {
          final active = i == currentIndex;
          final (icon, label) = _items[i];
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutBack,
              padding: EdgeInsets.symmetric(horizontal: active ? 16 : 12, vertical: 8),
              decoration: BoxDecoration(
                color: active ? const Color(0x336B5BFF) : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
                border: active
                    ? Border.all(color: IrColors.accentLight.withValues(alpha: 0.45))
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 19,
                    color: active ? IrColors.accentLight : IrColors.ink3,
                  ),
                  if (active) ...[
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: IrColors.ink,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}
