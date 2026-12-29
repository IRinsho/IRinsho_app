import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:irinsho_app/state/app_settings.dart';
import 'package:irinsho_app/theme/ir_theme.dart';
import 'package:irinsho_app/widgets/glass_dock.dart';
import 'package:irinsho_app/widgets/liquid_glass.dart';
import 'package:irinsho_app/widgets/lumi_media.dart';
import 'package:irinsho_app/widgets/lumi_ui.dart';

void main() {
  for (final width in [360.0, 600.0, 900.0, 1200.0]) {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('media layout $width $brightness text $scale', (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 900);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(MaterialApp(
            theme: buildIrTheme(brightness),
            home: MediaQuery(
              data: MediaQueryData(size: Size(width, 900), textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: LumiConstrainedBody(
                  child: Column(children: [
                    const LumiSectionHeader(title: '继续播放', actionLabel: '查看全部', onAction: _noop),
                    LumiCard(
                      padding: const EdgeInsets.all(12),
                      onTap: _noop,
                      child: Row(children: [
                        const SizedBox(width: 120, child: AspectRatio(aspectRatio: 16 / 9,
                          child: LumiNetworkImage(url: ''))),
                        const SizedBox(width: 12),
                        const Expanded(child: Text('测试卡片')),
                        LiquidGlassCircleButton(
                          icon: Icons.playlist_add_rounded,
                          onImageBackdrop: false,
                          onTap: _noop,
                        ),
                      ]),
                    ),
                    SizedBox(width: 220, child: AspectRatio(aspectRatio: 16 / 9,
                      child: LumiFeatureArt(url: '', portrait: true, settings: AppSettings()))),
                  ]),
                ),
                bottomNavigationBar: width < LumiDesign.desktopBreakpoint
                    ? GlassDock(currentIndex: 2, blurSigma: 0, springMotion: false, onChanged: (_) {})
                    : null,
              ),
            ),
          ));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('继续播放'), findsOneWidget);
        });
      }
    }
  }
}

void _noop() {}
