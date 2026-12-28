import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:irinsho_app/state/app_settings.dart';
import 'package:irinsho_app/theme/ir_theme.dart';
import 'package:irinsho_app/widgets/glass_dock.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('recent note and theme survive settings reload', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = AppSettings();
    await settings.load();
    await settings.recordRecentNote('note-1');
    await settings.setThemeMode(ThemeMode.system);
    final restored = AppSettings();
    await restored.load();
    expect(restored.recentNoteId, 'note-1');
    expect(restored.themeMode, ThemeMode.system);
  });

  testWidgets('dock exposes navigation labels and selects a tab', (tester) async {
    var selected = 0;
    await tester.pumpWidget(MaterialApp(
      theme: buildIrTheme(Brightness.dark),
      home: Scaffold(
        bottomNavigationBar: GlassDock(
          currentIndex: 0,
          blurSigma: 0,
          springMotion: false,
          onChanged: (index) => selected = index,
        ),
      ),
    ));
    expect(find.text('番剧'), findsOneWidget);
    await tester.tap(find.text('番剧'));
    await tester.pump();
    expect(selected, 2);
  });
}
