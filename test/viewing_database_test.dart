import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:irinsho_app/data/viewing_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test('legacy migration runs once and stats can be updated independently', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('lumiark_db_test');
    await databaseFactory.setDatabasesPath(dir.path);
    try {
      final legacy = jsonEncode({
        'entries': [{'id': 'one', 'title': 'first'}],
        'stats': [{'day': '2026-01-01', 'itemId': 'a', 'seconds': 10}],
      });
      final db = await ViewingDatabase.open(legacy);
      expect((await db.read())['entries'], hasLength(1));
      await db.write(stats: [{'day': '2026-01-01', 'itemId': 'a', 'seconds': 20}]);
      await db.db.close();
      final reopened = await ViewingDatabase.open(legacy);
      final data = await reopened.read();
      expect((data['stats'] as List).single['seconds'], 20);
      expect(data['entries'], hasLength(1));
      await reopened.db.close();
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
