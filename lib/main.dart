import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import 'data/archive_models.dart';
import 'data/archive_repo.dart';
import 'data/update_service.dart';
import 'pages/anime_page.dart';
import 'pages/atlas_page.dart';
import 'pages/home_page.dart';
import 'pages/notes_page.dart';
import 'pages/photos_page.dart';
import 'pages/profile_page.dart';
import 'state/app_settings.dart';
import 'theme/ir_theme.dart';
import 'widgets/glass_dock.dart';
import 'widgets/glass_update_dialog.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  final settings = AppSettings();
  await settings.load();
  runApp(IRinshoApp(settings: settings));
}

class IRinshoApp extends StatelessWidget {
  final AppSettings settings;

  const IRinshoApp({super.key, required this.settings});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        return MaterialApp(
          title: 'IRinsho',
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
        onJumpTab: (index) => setState(() => _tab = index),
      ),
      NotesPage(data: data, settings: widget.settings),
      AnimePage(settings: widget.settings),
      PhotosPage(data: data, settings: widget.settings),
      AtlasPage(data: data, settings: widget.settings),
      ProfilePage(
        data: data,
        settings: widget.settings,
        syncing: _syncing,
        onSync: _sync,
        onClearCache: _clearCache,
        onJumpTab: (index) => setState(() => _tab = index),
      ),
    ];

    final spring = widget.settings.springMotion;

    return Scaffold(
      extendBody: true,
      body: AnimatedSwitcher(
        duration: Duration(milliseconds: spring ? 280 : 120),
        switchInCurve: spring ? Curves.easeOutCubic : Curves.linear,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, anim) {
          return FadeTransition(
            opacity: anim,
            child: spring
                ? SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.02),
                      end: Offset.zero,
                    ).animate(anim),
                    child: child,
                  )
                : child,
          );
        },
        child: KeyedSubtree(key: ValueKey(_tab), child: pages[_tab]),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: ListenableBuilder(
          listenable: widget.settings,
          builder: (context, _) => GlassDock(
            currentIndex: _tab,
            blurSigma: widget.settings.glassBlur,
            springMotion: widget.settings.springMotion,
            onChanged: (i) {
              if (i == 2) {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AnimePage(settings: widget.settings),
                  ),
                );
                return;
              }
              setState(() => _tab = i);
            },
          ),
        ),
      ),
    );
  }
}
