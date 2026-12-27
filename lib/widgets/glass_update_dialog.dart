import 'dart:ui';

import 'package:flutter/material.dart';

import '../data/update_service.dart';
import '../theme/ir_theme.dart';
import 'bounce_tap.dart';

Future<void> showGlassUpdateDialog(
  BuildContext context, {
  required UpdateInfo info,
  required bool springMotion,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭更新弹窗',
    barrierColor: Colors.black.withValues(alpha: 0.48),
    transitionDuration: Duration(milliseconds: springMotion ? 320 : 140),
    pageBuilder: (ctx, _, __) => Center(
      child: Material(
        color: Colors.transparent,
        child: _LiquidGlassUpdateCard(
          info: info,
          springMotion: springMotion,
        ),
      ),
    ),
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(
        parent: anim,
        curve: springMotion ? const Cubic(0.21, 1.32, 0.38, 1.0) : Curves.easeOut,
        reverseCurve: Curves.easeIn,
      );
      return FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.88, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _LiquidGlassUpdateCard extends StatefulWidget {
  final UpdateInfo info;
  final bool springMotion;

  const _LiquidGlassUpdateCard({
    required this.info,
    required this.springMotion,
  });

  @override
  State<_LiquidGlassUpdateCard> createState() => _LiquidGlassUpdateCardState();
}

class _LiquidGlassUpdateCardState extends State<_LiquidGlassUpdateCard> {
  bool _downloading = false;
  double _progress = 0.0;
  String _status = '';
  String? _error;

  Future<void> _startInAppDownload() async {
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _progress = 0.0;
      _status = '准备下载安装包…';
      _error = null;
    });
    try {
      await UpdateService.downloadAndInstall(
        widget.info,
        onProgress: (pct, text) {
          if (!mounted) return;
          setState(() {
            _progress = pct;
            _status = text;
          });
        },
      );
      if (mounted) {
        setState(() {
          _downloading = false;
          _status = '已唤起系统安装界面';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    final info = widget.info;
    final maxNotesHeight = MediaQuery.sizeOf(context).height * 0.25;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 380),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
              color: p.isDark ? const Color(0xCC000000) : const Color(0x28181832),
              blurRadius: 42,
              offset: const Offset(0, 18),
            ),
            BoxShadow(
              color: p.accent.withValues(alpha: p.isDark ? 0.26 : 0.14),
              blurRadius: 34,
              spreadRadius: -4,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
            child: Container(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(30),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: p.isDark
                      ? [
                          Colors.white.withValues(alpha: 0.14),
                          const Color(0xB8141322),
                          p.accent.withValues(alpha: 0.14),
                        ]
                      : [
                          Colors.white.withValues(alpha: 0.92),
                          const Color(0xDCF3F2FF),
                          Colors.white.withValues(alpha: 0.72),
                        ],
                ),
                border: Border.all(
                  width: 1.2,
                  color: p.isDark
                      ? Colors.white.withValues(alpha: 0.26)
                      : Colors.white.withValues(alpha: 0.95),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(15),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [p.accent, p.accentLight],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: p.accent.withValues(alpha: 0.45),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: const Icon(Icons.system_update_rounded, color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '发现新版本',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                                color: p.ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: p.accent.withValues(alpha: p.isDark ? 0.28 : 0.14),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: p.accentLight.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Text(
                                info.tag,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: p.isDark ? Colors.white : p.accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '当前版本：${AppMeta.displayLabel}',
                    style: TextStyle(fontSize: 12.5, color: p.ink3),
                  ),
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: maxNotesHeight),
                    child: SingleChildScrollView(
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: p.isDark
                              ? Colors.black.withValues(alpha: 0.26)
                              : Colors.white.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: p.line),
                        ),
                        child: Text(
                          info.notes,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.55,
                            color: p.ink2,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_downloading || _status.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: _progress > 0 ? _progress : null,
                        minHeight: 6,
                        backgroundColor: Colors.white.withValues(alpha: 0.12),
                        valueColor: AlwaysStoppedAnimation(p.accentLight),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _status,
                      style: TextStyle(fontSize: 12, color: p.ink2, fontWeight: FontWeight.w600),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: const TextStyle(fontSize: 12, color: Color(0xFFEF4444)),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: BounceTap(
                          enabled: widget.springMotion,
                          onTap: () => Navigator.of(context).pop(),
                          child: Container(
                            height: 46,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: p.isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : Colors.black.withValues(alpha: 0.05),
                              border: Border.all(color: p.line),
                            ),
                            child: Text(
                              _downloading ? '后台关闭' : '稍后再说',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: p.ink2,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: BounceTap(
                          enabled: widget.springMotion,
                          onTap: _downloading ? () {} : _startInAppDownload,
                          child: Container(
                            height: 46,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [p.accent, p.accentLight],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: p.accent.withValues(alpha: 0.45),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Text(
                              _downloading
                                  ? '${(_progress * 100).round()}%'
                                  : (_error != null ? '重试下载' : '应用内更新'),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
