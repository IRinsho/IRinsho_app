import 'package:flutter/material.dart';

import '../data/tmdb_service.dart';
import '../data/update_service.dart';
import '../state/app_settings.dart';
import '../theme/ir_theme.dart';
import '../widgets/bounce_tap.dart';
import '../widgets/glass_update_dialog.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/lumi_ui.dart';
import 'anime_page.dart';
import 'appearance_page.dart';

class SettingsPage extends StatefulWidget {
  final AppSettings settings;
  final String defaultSyncUrl;
  final Future<void> Function() onClearCache;
  final Future<void> Function() onSync;

  const SettingsPage({
    super.key,
    required this.settings,
    required this.defaultSyncUrl,
    required this.onClearCache,
    required this.onSync,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _urlCtrl;
  late final TextEditingController _tmdbCtrl;
  late final TextEditingController _dandanIdCtrl;
  late final TextEditingController _dandanSecretCtrl;
  late final TextEditingController _customSourceCtrl;
  bool _clearing = false;
  bool _checkingUpdate = false;
  int _category = 0;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: widget.settings.customSyncUrl);
    _tmdbCtrl = TextEditingController(text: widget.settings.tmdbApiKey);
    _dandanIdCtrl = TextEditingController(text: widget.settings.dandanAppId);
    _dandanSecretCtrl = TextEditingController(text: widget.settings.dandanAppSecret);
    _customSourceCtrl = TextEditingController(text: widget.settings.customSourceUrl);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _tmdbCtrl.dispose();
    _dandanIdCtrl.dispose();
    _dandanSecretCtrl.dispose();
    _customSourceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    return ListenableBuilder(
      listenable: widget.settings,
      builder: (context, _) {
        final s = widget.settings;
        return Scaffold(
          appBar: AppBar(
            title: Text(
              '设置',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.ink),
            ),
          ),
          body: LumiConstrainedBody(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 42),
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (var i = 0; i < 5; i++) Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(['外观与阅读', '播放与番剧', '服务器', '同步与数据', '关于'][i]),
                      selected: _category == i,
                      onSelected: (_) => setState(() => _category = i),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 18),
              if (_category == 0) ...[
              _SectionTitle(label: '外观与动效', p: p),
              _SettingsCard(
                p: p,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('主题模式', style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 12),
                        SegmentedButton<ThemeMode>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: ThemeMode.dark, label: Text('深色')),
                            ButtonSegment(value: ThemeMode.light, label: Text('浅色')),
                            ButtonSegment(value: ThemeMode.system, label: Text('系统')),
                          ],
                          selected: {s.themeMode},
                          onSelectionChanged: (set) => s.setThemeMode(set.first),
                          style: ButtonStyle(
                            backgroundColor: WidgetStateProperty.resolveWith(
                              (st) => st.contains(WidgetState.selected)
                                  ? p.accent.withValues(alpha: p.isDark ? 0.34 : 0.16)
                                  : Colors.transparent,
                            ),
                            foregroundColor: WidgetStateProperty.resolveWith(
                              (st) => st.contains(WidgetState.selected) ? p.ink : p.ink2,
                            ),
                            side: WidgetStatePropertyAll(BorderSide(color: p.line)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: p.line),
                  ListTile(leading: Icon(Icons.palette_outlined, color: p.accentLight),
                    title: const Text('外观与色彩'), subtitle: const Text('主题、海报强调色和取色诊断'),
                    trailing: const Icon(Icons.chevron_right_rounded), onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => AppearancePage(settings: s)))),
                  Divider(height: 1, color: p.line),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                    title: Text('弹性动效', style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                    subtitle: Text('开启 Dock 与卡片的弹簧回弹反馈', style: TextStyle(color: p.ink3, fontSize: 12.5)),
                    value: s.springMotion,
                    onChanged: s.setSpringMotion,
                  ),
                  Divider(height: 1, color: p.line),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('Dock 毛玻璃模糊', style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                            const Spacer(),
                            Text(
                              s.glassBlur.toStringAsFixed(0),
                              style: TextStyle(color: p.accentLight, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                        Slider(
                          value: s.glassBlur,
                          min: 0,
                          max: 30,
                          divisions: 15,
                          onChanged: s.setGlassBlur,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              ],
              if (_category == 1) ...[
              _SectionTitle(label: '番剧、TMDB 与弹幕', p: p),
              _SettingsCard(
                p: p,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('动漫线条锐化', style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        Text(
                          '增强亮度细节并限制白边，播放时也可切换强度',
                          style: TextStyle(color: p.ink3, fontSize: 12),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            for (var tier = 0; tier <= 4; tier++)
                              ChoiceChip(
                                label: Text(AppSettings.animeSrLabelFor(tier)),
                                selected: s.animeSrTier == tier,
                                onSelected: (_) => s.setAnimeSrTier(tier),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: p.line),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                    title: Text('Emby 仅检索动漫', style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                    subtitle: Text('优先只读取命名为动漫/动画/番剧的媒体库或对应标签', style: TextStyle(color: p.ink3, fontSize: 12.5)),
                    value: s.embyAnimeOnly,
                    onChanged: s.setEmbyAnimeOnly,
                  ),
                  Divider(height: 1, color: p.line),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('自定义在线源 API（JSON / CMS）', style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        Text(
                          '支持标准 CMS VOD API（?ac=detail&wd=...）或自定义 { "items": [...] } JSON 接口，不内置第三方站源',
                          style: TextStyle(color: p.ink3, fontSize: 12),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _customSourceCtrl,
                          style: TextStyle(color: p.ink, fontSize: 13.5),
                          decoration: const InputDecoration(
                            hintText: 'https://your-api.example.com/api.php/provide/vod/',
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: BounceTap(
                                enabled: s.springMotion,
                                onTap: () async {
                                  await s.setCustomSourceUrl(_customSourceCtrl.text);
                                  if (!mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('已保存自定义在线源地址'),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                },
                                child: Container(
                                  height: 40,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: p.accent,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Text('保存源地址', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            TextButton(
                              onPressed: () async {
                                _customSourceCtrl.clear();
                                await s.setCustomSourceUrl('');
                              },
                              child: Text('清空', style: TextStyle(color: p.ink2)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: p.line),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('TMDB API Key / Token', style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        Text(
                          '用于获取海报与播放器的透明 Logo 标志（支持 v3 API Key 或 v4 Bearer Token）',
                          style: TextStyle(color: p.ink3, fontSize: 12),
                        ),
                        const SizedBox(height: 10),
                        SecretTextField(
                          controller: _tmdbCtrl,
                          hasSavedValue: s.hasTmdbKey,
                          style: TextStyle(color: p.ink, fontSize: 13.5),
                          decoration: const InputDecoration(
                            hintText: '填入 TMDB API Key 或 Access Token',
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: BounceTap(
                                enabled: s.springMotion,
                                onTap: () async {
                                  TmdbService.clearMemoryCache();
                                  await s.setTmdbApiKey(_tmdbCtrl.text);
                                  if (!mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('已保存 TMDB Key'),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                },
                                child: Container(
                                  height: 40,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: p.accent,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Text('保存 Key', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            TextButton(
                              onPressed: () async {
                                _tmdbCtrl.clear();
                                TmdbService.clearMemoryCache();
                                await s.setTmdbApiKey('');
                              },
                              child: Text('清空', style: TextStyle(color: p.ink2)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: p.line),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                    title: Text('默认开启弹幕', style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                    subtitle: Text('进入播放器时自动加载并显示弹弹Play弹幕', style: TextStyle(color: p.ink3, fontSize: 12.5)),
                    value: s.danmakuEnabled,
                    onChanged: s.setDanmakuEnabled,
                  ),
                  Divider(height: 1, color: p.line),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('弹幕透明度', style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                            const Spacer(),
                            Text(
                              '${(s.danmakuOpacity * 100).round()}%',
                              style: TextStyle(color: p.accentLight, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                        Slider(
                          value: s.danmakuOpacity,
                          min: 0.25,
                          max: 1.0,
                          divisions: 15,
                          onChanged: s.setDanmakuOpacity,
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: p.line),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('弹幕字号', style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                            const Spacer(),
                            Text(
                              '${(s.danmakuFontScale * 100).round()}%',
                              style: TextStyle(color: p.accentLight, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                        Slider(
                          value: s.danmakuFontScale,
                          min: 0.75,
                          max: 1.5,
                          divisions: 15,
                          onChanged: s.setDanmakuFontScale,
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: p.line),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('弹弹Play 鉴权（可选）', style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        Text(
                          '若公共接口返回 401/403，可填写自己的 AppId 与 AppSecret',
                          style: TextStyle(color: p.ink3, fontSize: 12),
                        ),
                        const SizedBox(height: 10),
                        SecretTextField(
                          controller: _dandanIdCtrl,
                          hasSavedValue: s.dandanAppId.isNotEmpty,
                          style: TextStyle(color: p.ink, fontSize: 13.5),
                          decoration: const InputDecoration(hintText: 'AppId'),
                        ),
                        const SizedBox(height: 8),
                        SecretTextField(
                          controller: _dandanSecretCtrl,
                          hasSavedValue: s.dandanAppSecret.isNotEmpty,
                          style: TextStyle(color: p.ink, fontSize: 13.5),
                          decoration: const InputDecoration(hintText: 'AppSecret'),
                        ),
                        const SizedBox(height: 10),
                        BounceTap(
                          enabled: s.springMotion,
                          onTap: () async {
                            await s.saveDandanAuth(
                              appId: _dandanIdCtrl.text,
                              appSecret: _dandanSecretCtrl.text,
                            );
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('已保存弹弹Play 鉴权配置'),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          child: Container(
                            height: 40,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: p.accent,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text('保存弹幕鉴权', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              ],
              if (_category == 0) ...[
              const SizedBox(height: 22),
              _SectionTitle(label: '阅读排版', p: p),
              _SettingsCard(
                p: p,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('笔记阅读字号', style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                            const Spacer(),
                            Text(
                              '${(s.noteFontScale * 100).round()}%',
                              style: TextStyle(color: p.accentLight, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                        Slider(
                          value: s.noteFontScale,
                          min: 0.85,
                          max: 1.35,
                          divisions: 10,
                          onChanged: s.setNoteFontScale,
                        ),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: p.panelElevated,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: p.line),
                          ),
                          child: Text(
                            '预览：把想法写下来，把喜欢的留下来。',
                            style: TextStyle(
                              fontSize: 15 * s.noteFontScale,
                              height: 1.6,
                              color: p.ink2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              ],
              if (_category == 2) ...[
              _SectionTitle(label: '影音服务器', p: p),
              _SettingsCard(p: p, children: [ListTile(
                leading: Icon(Icons.dns_rounded, color: p.accentLight),
                title: Text('Emby 服务器', style: TextStyle(color: p.ink)),
                subtitle: Text(s.hasEmbyConfig ? s.embyServerUrl : '尚未连接', style: TextStyle(color: p.ink3)),
                trailing: Icon(Icons.chevron_right_rounded, color: p.ink3),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => AnimePage(settings: s, serverOnly: true),
                )),
              )]),
              ],
              if (_category == 3) ...[
              _SectionTitle(label: '同步与缓存', p: p),
              _SettingsCard(
                p: p,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('自定义同步地址', style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        Text(
                          '留空默认使用：${widget.defaultSyncUrl}',
                          style: TextStyle(color: p.ink3, fontSize: 12),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _urlCtrl,
                          style: TextStyle(color: p.ink, fontSize: 13.5),
                          decoration: const InputDecoration(
                            hintText: '留空即使用默认地址',
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: BounceTap(
                                enabled: s.springMotion,
                                onTap: () async {
                                  await s.setCustomSyncUrl(_urlCtrl.text);
                                  if (!mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('已保存同步地址'),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                },
                                child: Container(
                                  height: 40,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: p.accent,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Text('保存地址', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            TextButton(
                              onPressed: () async {
                                _urlCtrl.clear();
                                await s.setCustomSyncUrl('');
                              },
                              child: Text('恢复默认', style: TextStyle(color: p.ink2)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: p.line),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                    leading: Icon(Icons.sync_rounded, color: p.accentLight),
                    title: Text('立即从远程同步', style: TextStyle(color: p.ink, fontSize: 14.5)),
                    onTap: () => widget.onSync(),
                  ),
                  Divider(height: 1, color: p.line),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                    leading: const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444)),
                    title: const Text('清除本地离线缓存', style: TextStyle(color: Color(0xFFEF4444), fontSize: 14.5)),
                    subtitle: Text('恢复为 APK 内置初始快照', style: TextStyle(color: p.ink3, fontSize: 12)),
                    trailing: _clearing
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : null,
                    onTap: _clearing
                        ? null
                        : () async {
                            setState(() => _clearing = true);
                            await widget.onClearCache();
                            if (!mounted) return;
                            setState(() => _clearing = false);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('已清除缓存并恢复内置快照'),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                  ),
                ],
              ),
              ],
              if (_category == 4) ...[
              _SectionTitle(label: '关于与更新', p: p),
              _SettingsCard(
                p: p,
                children: [
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    leading: Icon(Icons.system_update_rounded, color: p.accentLight),
                    title: Text('检查更新', style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                    subtitle: Text('当前版本：${AppMeta.displayLabel}', style: TextStyle(color: p.ink3, fontSize: 12.5)),
                    trailing: _checkingUpdate
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: p.accentLight),
                          )
                        : Icon(Icons.chevron_right_rounded, color: p.ink3),
                    onTap: _checkingUpdate
                        ? null
                        : () async {
                            setState(() => _checkingUpdate = true);
                            try {
                              final info = await UpdateService.checkLatest();
                              if (!mounted) return;
                              if (info.hasUpdate) {
                                await showGlassUpdateDialog(
                                  context,
                                  info: info,
                                  springMotion: s.springMotion,
                                );
                              } else {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('当前已是最新版本（${AppMeta.displayLabel}）'),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              }
                            } catch (e) {
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(e.toString().replaceFirst('Exception: ', '')),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            } finally {
                              if (mounted) setState(() => _checkingUpdate = false);
                            }
                          },
                  ),
                ],
              ),
              ],
            ],
            ),
          ),
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String label;
  final IrPalette p;

  const _SectionTitle({required this.label, required this.p});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 8),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.2,
          color: p.ink3,
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final IrPalette p;
  final List<Widget> children;

  const _SettingsCard({required this.p, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: p.panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}
