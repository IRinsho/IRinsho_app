import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:irinsho_app/state/app_settings.dart';
import 'package:irinsho_app/theme/ir_theme.dart';
import 'package:irinsho_app/widgets/glass_dock.dart';
import 'package:irinsho_app/widgets/lumi_media.dart';

void main() {
  for (final width in [360.0, 600.0, 900.0]) {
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
                body: Column(children: [
                  const LumiSectionHeader(title: '继续播放', actionLabel: '查看全部', onAction: _noop),
                  SizedBox(width: 220, child: AspectRatio(aspectRatio: 16 / 9,
                    child: LumiFeatureArt(url: '', portrait: true, settings: AppSettings()))),
                ]),
                bottomNavigationBar: GlassDock(currentIndex: 2, blurSigma: 0,
                  springMotion: false, onChanged: (_) {}),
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
