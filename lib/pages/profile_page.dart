import 'package:flutter/material.dart';

import '../data/archive_models.dart';
import '../state/app_settings.dart';
import '../theme/ir_theme.dart';
import '../widgets/bounce_tap.dart';
import 'settings_page.dart';
import 'navigation_layout_page.dart';
import 'viewing_space_page.dart';

class ProfilePage extends StatelessWidget {
  final ArchiveData data;
  final AppSettings settings;
  final bool syncing;
  final Future<void> Function() onSync;
  final Future<void> Function() onClearCache;
  final ValueChanged<int> onJumpTab;

  const ProfilePage({
    super.key,
    required this.data,
    required this.settings,
    required this.syncing,
    required this.onSync,
    required this.onClearCache,
    required this.onJumpTab,
  });

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    final isDark = p.isDark;

    return Container(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0.65, -0.82),
          radius: 1.0,
          colors: [p.heroGlow, p.bg],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 114),
          children: [
            Text(
              'PROFILE / 05',
              style: TextStyle(fontSize: 11, letterSpacing: 2, color: p.accentLight, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 18),
            // 个人名片头
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: p.panel,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: p.line),
                boxShadow: [
                  if (!isDark)
                    const BoxShadow(
                      color: Color(0x0E16162A),
                      blurRadius: 24,
                      offset: Offset(0, 10),
                    ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [p.accent, p.accentLight],
                      ),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'IR',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          data.site.name,
                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: p.ink),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          data.site.homeMotto,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, height: 1.45, color: p.ink2),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // 档案统计概览
            Row(
              children: [
                _MiniStat(label: '笔记', value: '${data.notes.length}', p: p, spring: settings.springMotion, onTap: () => onJumpTab(1)),
                const SizedBox(width: 10),
                _MiniStat(label: '照片', value: '${data.photos.length}', p: p, spring: settings.springMotion, onTap: () => onJumpTab(3)),
                const SizedBox(width: 10),
                _MiniStat(label: '图谱', value: '浏览', p: p, spring: settings.springMotion, onTap: () => onJumpTab(4)),
              ],
            ),
            const SizedBox(height: 22),
            // 快捷操作组
            Container(
              decoration: BoxDecoration(
                color: p.panel,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: p.line),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    secondary: Icon(
                      isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                      color: p.accentLight,
                    ),
                    title: Text('深色主题', style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                    subtitle: Text(isDark ? '已开启纯黑暗夜模式' : '当前为浅色纸感模式', style: TextStyle(color: p.ink3, fontSize: 12.5)),
                    value: isDark,
                    onChanged: (v) => settings.setThemeMode(v ? ThemeMode.dark : ThemeMode.light),
                  ),
                  Divider(height: 1, color: p.line),
                  ListTile(leading: Icon(Icons.dashboard_customize_outlined, color: p.accentLight),
                    title: Text('导航布局', style: TextStyle(color: p.ink)),
                    subtitle: Text('调整入口顺序与显示', style: TextStyle(color: p.ink2)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const NavigationLayoutPage()))),
                  Divider(height: 1, color: p.line),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    leading: Icon(Icons.auto_stories_rounded, color: p.accentLight),
                    title: Text('观影空间', style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                    subtitle: Text('手账、镜头书签、报告与关联图谱', style: TextStyle(color: p.ink3, fontSize: 12.5)),
                    trailing: Icon(Icons.chevron_right_rounded, color: p.ink3),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => ViewingSpacePage(archive: data, settings: settings),
                    )),
                  ),
                  Divider(height: 1, color: p.line),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    leading: syncing
                        ? SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: p.accentLight),
                          )
                        : Icon(Icons.sync_rounded, color: p.accentLight),
                    title: Text(syncing ? '正在同步…' : '同步远程档案', style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      data.generatedAt.isNotEmpty ? '快照时间：${data.generatedAt.split('T').first}' : '点击拉取最新笔记与相册',
                      style: TextStyle(color: p.ink3, fontSize: 12.5),
                    ),
                    trailing: Icon(Icons.chevron_right_rounded, color: p.ink3),
                    onTap: syncing ? null : () => onSync(),
                  ),
                  Divider(height: 1, color: p.line),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    leading: Icon(Icons.tune_rounded, color: p.accentLight),
                    title: Text('设置', style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                    subtitle: Text('外观、毛玻璃模糊、弹性动效、字号与缓存', style: TextStyle(color: p.ink3, fontSize: 12.5)),
                    trailing: Icon(Icons.chevron_right_rounded, color: p.ink3),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => SettingsPage(
                          settings: settings,
                          defaultSyncUrl: data.site.resolveUrl('data/archive.json'),
                          onClearCache: onClearCache,
                          onSync: onSync,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Center(
              child: Text(
                'IRinsho Archive · v0.2.0',
                style: TextStyle(fontSize: 12, color: p.ink3, letterSpacing: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final IrPalette p;
  final bool spring;
  final VoidCallback onTap;

  const _MiniStat({
    required this.label,
    required this.value,
    required this.p,
    required this.spring,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: BounceTap(
        enabled: spring,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
          decoration: BoxDecoration(
            color: p.panel,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: p.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: p.ink)),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(fontSize: 12, color: p.ink3)),
            ],
          ),
        ),
      ),
    );
  }
}
