import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Serializes operations on the native player and invalidates stale work when
/// a different media item is selected or the page closes.
class PlaybackSession {
  int _generation = 0;
  bool wantsPlayback = true;
  Future<void> _tail = Future.value();

  int get generation => _generation;
  int invalidate() => ++_generation;
  bool isCurrent(int ticket) => ticket == _generation;

  Future<void> run(int ticket, Future<void> Function() action) {
    final work = _tail.then((_) async {
      if (isCurrent(ticket)) await action();
    });
    _tail = work.catchError((Object _) {});
    return work;
  }
}

abstract final class PlaybackPosition {
  static String key(String server, String item, {String user = ''}) =>
      'lumiark_position_${sha256.convert(utf8.encode('$server|$user|$item'))}';

  /// Emby does not always provide a modification timestamp. Conflicting
  /// positions remain a user choice when the source cannot be ordered.
  static bool needsChoice(int serverSeconds, int localSeconds) =>
      serverSeconds >= 5 && localSeconds >= 5 && (serverSeconds - localSeconds).abs() >= 30;

  static int suggested(int serverSeconds, int localSeconds) =>
      serverSeconds < 5 ? localSeconds : serverSeconds;
}
