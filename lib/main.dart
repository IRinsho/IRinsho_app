import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import 'data/archive_models.dart';
import 'data/archive_repo.dart';
import 'data/update_service.dart';
import 'data/viewing_store.dart';
import 'data/home_layout.dart';
import 'data/navigation_layout.dart';
import 'pages/anime_page.dart';
import 'pages/atlas_page.dart';
import 'pages/home_page.dart';
import 'pages/global_search_page.dart';
import 'pages/notes_page.dart';
import 'pages/photos_page.dart';
import 'pages/profile_page.dart';
import 'state/app_settings.dart';
import 'theme/ir_theme.dart';
import 'widgets/glass_dock.dart';
import 'widgets/glass_update_dialog.dart';
import 'widgets/media_motion.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  final settings = AppSettings();
  await settings.load();
  await ViewingStore.instance.load();
  await HomeLayout.instance.load();
  await NavigationLayout.instance.load();
  runApp(IRinshoApp(settings: settings));
}

class IRinshoApp extends StatelessWidget {
  final AppSettings settings;

  const IRinshoApp({super.key, required this.settings});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([settings.themeChanges, settings.chromeChanges, NavigationLayout.instance]),
      builder: (context, _) {
        return MaterialApp(
          title: 'LumiArk',
          debugShowCheckedModeBanner: false,
          themeMode: settings.themeMode,
          theme: buildIrTheme(Brightness.light),
          darkTheme: buildIrTheme(Brightness.dark),
          home: ArchiveShell(settings: settings),
        );
      },
    );
  }
}

class ArchiveShell extends StatefulWidget {
  final AppSettings settings;

  const ArchiveShell({super.key, required this.settings});

  @override
  State<ArchiveShell> createState() => _ArchiveShellState();
}

class _ArchiveShellState extends State<ArchiveShell> {
  final _repo = ArchiveRepo();
  ArchiveData? _data;
  int _tab = 0;
  final Set<int> _visited = {0};
  List<int> get _dockTabs => NavigationLayout.instance.visible;
  bool _syncing = false;

  void _selectTab(int index) {
    if (index < 0 || index > 5) return;
    if (index == 4 && _data != null) {
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => AtlasPage(data: _data!, settings: widget.settings),
      ));
      return;
    }
    setState(() {
      _visited.add(index);
      _tab = index;
    });
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await _repo.loadLocal();
    if (!mounted) return;
    setState(() => _data = data);
    _checkUpdateSilently();
  }

  Future<void> _checkUpdateSilently() async {
    try {
      final info = await UpdateService.checkLatest();
      if (!mounted || !info.hasUpdate) return;
      final shouldShow = await UpdateService.shouldAutoPrompt(info.tag);
      if (!mounted || !shouldShow) return;
      await UpdateService.markPrompted(info.tag);
      if (!mounted) return;
      await showGlassUpdateDialog(
        context,
        info: info,
        springMotion: widget.settings.springMotion,
      );
    } catch (_) {
      // 静默检查失败不打扰离线使用
    }
  }

  Future<void> _sync() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      final fresh = await _repo.syncRemote(customUrl: widget.settings.customSyncUrl);
      if (!mounted) return;
      setState(() => _data = fresh);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已同步：${fresh.notes.length} 篇笔记 · ${fresh.photos.length} 张图'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _clearCache() async {
    await _repo.clearCache();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final p = IrPalette.of(context);
    if (data == null) {
      return Scaffold(
        body: Center(child: CircularProgressIndicator(color: p.accentLight)),
      );
    }

    final pages = [
      HomePage(
        data: data,
        settings: widget.settings,
        syncing: _syncing,
        onSync: _sync,
        onJumpTab: _selectTab,
        onSearch: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) =>
          GlobalSearchPage(settings: widget.settings, archive: data))),
      ),
      NotesPage(data: data, settings: widget.settings),
      AnimePage(settings: widget.settings, embedded: true, active: _tab == 2, archive: data),
      PhotosPage(data: data, settings: widget.settings),
      AtlasPage(data: data, settings: widget.settings),
      ProfilePage(
        data: data,
        settings: widget.settings,
        syncing: _syncing,
        onSync: _sync,
        onClearCache: _clearCache,
        onJumpTab: _selectTab,
      ),
    ];

    final content = FadingIndexedStack(
        index: _tab,
        motion: widget.settings.springMotion,
        children: [
          for (var i = 0; i < pages.length; i++)
            _visited.contains(i) ? pages[i] : const SizedBox.shrink(),
        ],
      );
    if (MediaQuery.sizeOf(context).width >= 900) {
      return Scaffold(body: SafeArea(child: Row(children: [
        NavigationRail(
          extended: MediaQuery.sizeOf(context).width >= 1200,
          labelType: MediaQuery.sizeOf(context).width >= 1200 ? NavigationRailLabelType.none : NavigationRailLabelType.all,
          selectedIndex: _dockTabs.indexOf(_tab).clamp(0, _dockTabs.length - 1),
          onDestinationSelected: (i) => _selectTab(_dockTabs[i]),
          destinations: [
            for (final id in _dockTabs) NavigationRailDestination(icon: Icon(NavigationLayout.destinations[id]!.$1),
              label: Text(NavigationLayout.destinations[id]!.$2)),
          ],
        ),
        const VerticalDivider(width: 1),
        Expanded(child: content),
      ])));
    }
    return Scaffold(
      extendBody: true,
      body: content,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(gradient: LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [p.bg.withValues(alpha: 0), p.bg.withValues(alpha: .92), p.bg],
          stops: const [0, .32, 1],
        )),
        child: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: ListenableBuilder(
          listenable: widget.settings,
          builder: (context, _) => GlassDock(
            currentIndex: _dockTabs.contains(_tab) ? _dockTabs.indexOf(_tab) : 0,
            items: [for (final id in _dockTabs) NavigationLayout.destinations[id]!],
            blurSigma: widget.settings.glassBlur,
            springMotion: widget.settings.springMotion && !MediaQuery.disableAnimationsOf(context),
            onChanged: (i) => _selectTab(_dockTabs[i]),
          ),
        ),
        ),
      ),
    );
  }
}
