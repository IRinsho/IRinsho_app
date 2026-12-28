import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:irinsho_app/data/emby_service.dart';
import 'package:irinsho_app/widgets/media_motion.dart';

void main() {
  test('video range labels follow source metadata', () {
    String range(Map<String, dynamic> json) => EmbyStreamInfo.fromJson(json).videoRange;
    expect(range({'VideoRangeType': 'DOVIWithHDR10'}), 'Dolby Vision');
    expect(range({'ColorTransfer': 'arib-std-b67'}), 'HLG');
    expect(range({'ColorTransfer': 'smpte2084'}), 'HDR');
    expect(range({'VideoRange': 'SDR'}), 'SDR');
    expect(range({}), isEmpty);
  });

  testWidgets('fading navigation keeps page state', (tester) async {
    var index = 0;
    await tester.pumpWidget(MaterialApp(home: StatefulBuilder(builder: (context, setState) => Scaffold(
      body: Column(children: [
        Expanded(child: FadingIndexedStack(index: index, motion: false, children: const [
          TextField(), Center(child: Text('第二页')),
        ])),
        TextButton(onPressed: () => setState(() => index = 1 - index), child: const Text('切换')),
      ]),
    ))));
    await tester.enterText(find.byType(TextField), '草稿');
    await tester.tap(find.text('切换'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('切换'));
    await tester.pumpAndSettle();
    expect(find.text('草稿'), findsOneWidget);
  });

  testWidgets('static skeleton fits a phone viewport', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: MediaSkeleton(motion: false))));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
