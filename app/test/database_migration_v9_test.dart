import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:opotest/database/app_database.dart';
import 'package:opotest/models/local_user.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Migración v9: no debe fallar si `favorite_temario_nodes` ya existe (APK intermedio).
void main() {
  test('upgrade v9 tolera favorite_temario_nodes preexistente', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    final path = p.join(
      Directory.systemTemp.path,
      'opotest_mig_v9_${DateTime.now().microsecondsSinceEpoch}.db',
    );
    final file = File(path);

    try {
      final db8 = await openDatabase(
        path,
        version: 8,
        onCreate: (db, version) async {
          await db.execute('CREATE TABLE sync_meta (key TEXT PRIMARY KEY, value TEXT)');
        },
      );
      await db8.execute('''
        CREATE TABLE favorite_temario_nodes (
          user_id TEXT NOT NULL,
          node_key TEXT NOT NULL,
          created_at TEXT NOT NULL,
          PRIMARY KEY (user_id, node_key)
        )
      ''');
      await db8.close();

      await AppDatabase.initFromFileForTest(path);
      final db = AppDatabase();
      final user = LocalUser(
        id: 'u1',
        name: 'Test',
        createdAt: DateTime.parse('2026-01-01T00:00:00'),
      );
      await db.upsertUser(user);
      await db.setFavoriteTemarioNode(
        userId: user.id,
        nodeKey: 't|1|100',
        favorite: true,
      );
      expect(await db.favoriteTemarioNodeKeys(user.id), {'t|1|100'});
    } finally {
      await AppDatabase.disposeForTest();
      if (file.existsSync()) file.deleteSync();
    }
  });
}