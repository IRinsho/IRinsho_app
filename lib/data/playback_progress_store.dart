import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import 'emby_service.dart';

/// Stores pending progress without credentials. A successful response only
/// clears the revision that was sent, preserving newer local updates.
class PlaybackProgressStore {
  PlaybackProgressStore._();
  static final instance = PlaybackProgressStore._();
  Future<Database>? _database;
  final _syncing = <String, Future<void>>{};

  Future<Database> _open() => _database ??= _openDatabase().catchError((Object error) {
    _database = null;
    throw error;
  });

  Future<Database> _openDatabase() async => openDatabase(
    '${await getDatabasesPath()}/lumiark_progress_v1.db', version: 1,
    onCreate: (db, _) async {
      await db.execute('CREATE TABLE progress (scope TEXT NOT NULL, item TEXT NOT NULL, '
        'ticks INTEGER NOT NULL, paused INTEGER NOT NULL, stopped INTEGER NOT NULL, '
        'revision INTEGER NOT NULL, dirty INTEGER NOT NULL, PRIMARY KEY(scope, item))');
    });

  static String scope(String server, String user) =>
    sha256.convert(utf8.encode('$server|$user')).toString();

  Future<void> record({required String server, required String user, required String item,
    required int ticks, required bool paused, required bool stopped}) async {
    final db = await _open();
    await db.insert('progress', {'scope': scope(server, user), 'item': item, 'ticks': ticks,
      'paused': paused ? 1 : 0, 'stopped': stopped ? 1 : 0,
      'revision': DateTime.now().microsecondsSinceEpoch, 'dirty': 1},
      conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> flush({required String server, required String user, required String apiKey}) {
    final key = scope(server, user);
    final existing = _syncing[key];
    if (existing != null) return existing;
    late final Future<void> work;
    work = _flush(key, server, apiKey).whenComplete(() {
      if (identical(_syncing[key], work)) _syncing.remove(key);
    });
    _syncing[key] = work;
    return work;
  }

  Future<void> _flush(String scopeKey, String server, String apiKey) async {
    final db = await _open();
    for (var pass = 0; pass < 4; pass++) {
      final rows = await db.query('progress', where: 'scope = ? AND dirty = 1', whereArgs: [scopeKey]);
      if (rows.isEmpty) return;
      for (final row in rows) {
        final ok = await EmbyService.reportPlaybackProgress(serverUrl: server, apiKey: apiKey,
          itemId: row['item'] as String, positionTicks: row['ticks'] as int,
          isPaused: row['paused'] == 1, stopped: row['stopped'] == 1);
        if (!ok) return;
        await db.update('progress', {'dirty': 0}, where: 'scope = ? AND item = ? AND revision = ?',
          whereArgs: [scopeKey, row['item'], row['revision']]);
      }
    }
  }
}
