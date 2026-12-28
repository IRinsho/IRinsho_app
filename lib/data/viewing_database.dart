import 'dart:convert';

import 'package:sqflite/sqflite.dart';

/// Indexed records keep frequent viewing-stat updates independent of the
/// size of the user's journal. The original preferences are retained as a
/// migration backup.
class ViewingDatabase {
  final Database db;
  ViewingDatabase._(this.db);

  static Future<ViewingDatabase> open(String? legacy) async {
    final path = '${await getDatabasesPath()}/lumiark_viewing_v1.db';
    final db = await openDatabase(path, version: 1, onCreate: (db, version) async {
      await db.execute('CREATE TABLE entries (id TEXT PRIMARY KEY, position INTEGER NOT NULL, payload TEXT NOT NULL)');
      await db.execute('CREATE TABLE stats (day TEXT NOT NULL, item_id TEXT NOT NULL, payload TEXT NOT NULL, PRIMARY KEY(day, item_id))');
      await db.execute('CREATE TABLE metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
    });
    try {
      await db.transaction((txn) async {
        if ((await txn.query('metadata', where: 'key = ?', whereArgs: ['legacy_imported'])).isNotEmpty) return;
        if (legacy != null && legacy.isNotEmpty) {
          final data = jsonDecode(legacy) as Map<String, dynamic>;
          final entries = data['entries'] as List? ?? const [];
          for (var i = 0; i < entries.length; i++) {
            final row = entries[i];
            if (row is Map && row['id'] is String) {
              await txn.insert('entries', {'id': row['id'], 'position': i, 'payload': jsonEncode(row)},
                conflictAlgorithm: ConflictAlgorithm.ignore);
            }
          }
          for (final row in data['stats'] as List? ?? const []) {
            if (row is Map && row['day'] is String && row['itemId'] is String) {
              await txn.insert('stats', {'day': row['day'], 'item_id': row['itemId'], 'payload': jsonEncode(row)},
                conflictAlgorithm: ConflictAlgorithm.ignore);
            }
          }
        }
        await txn.insert('metadata', {'key': 'legacy_imported', 'value': '1'});
      });
      return ViewingDatabase._(db);
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  Future<Map<String, dynamic>> read() async {
    final entries = await db.query('entries', orderBy: 'position ASC');
    final stats = await db.query('stats');
    return {
      'entries': entries.map((e) => jsonDecode(e['payload'] as String)).toList(),
      'stats': stats.map((e) => jsonDecode(e['payload'] as String)).toList(),
    };
  }

  Future<void> write({List<Map<String, dynamic>>? entries, List<Map<String, dynamic>> stats = const []}) async {
    await db.transaction((txn) async {
      if (entries != null) {
        await txn.delete('entries');
        final batch = txn.batch();
        for (var i = 0; i < entries.length; i++) {
          batch.insert('entries', {'id': entries[i]['id'], 'position': i, 'payload': jsonEncode(entries[i])});
        }
        await batch.commit(noResult: true);
      }
      final batch = txn.batch();
      for (final stat in stats) {
        batch.insert('stats', {'day': stat['day'], 'item_id': stat['itemId'], 'payload': jsonEncode(stat)},
          conflictAlgorithm: ConflictAlgorithm.replace);
      }
      if (stats.isNotEmpty) await batch.commit(noResult: true);
    });
  }
}
