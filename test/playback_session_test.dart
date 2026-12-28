import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:irinsho_app/data/playback_session.dart';

void main() {
  test('stale operations are skipped and native operations remain ordered', () async {
    final session = PlaybackSession();
    final gate = Completer<void>();
    final events = <String>[];
    final first = session.run(session.generation, () async {
      events.add('start');
      await gate.future;
      events.add('finish');
    });
    await Future<void>.delayed(Duration.zero);
    final stale = session.run(session.generation, () async => events.add('stale'));
    final ticket = session.invalidate();
    final next = session.run(ticket, () async => events.add('next'));
    gate.complete();
    await Future.wait([first, stale, next]);
    expect(events, ['start', 'finish', 'next']);
  });

  test('resume conflict and server scopes are deterministic', () {
    expect(PlaybackPosition.needsChoice(60, 90), isTrue);
    expect(PlaybackPosition.needsChoice(60, 89), isFalse);
    expect(PlaybackPosition.suggested(0, 42), 42);
    expect(PlaybackPosition.key('server-a', '1'), isNot(PlaybackPosition.key('server-b', '1')));
  });
}
