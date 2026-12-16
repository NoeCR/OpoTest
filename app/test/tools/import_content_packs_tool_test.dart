import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:opotest/database/app_database.dart';
import 'package:opotest/features/backup/data/content_backup_repository_impl.dart';
import 'package:opotest/features/backup/domain/backup_validation.dart';

/// Importa uno o más content_backup sobre una copia de `opotest.db` (p. ej. tablet).
///
///   OPOTEST_DB_PATH=c:\...\opotest.db
///   OPOTEST_IMPORT=c:\...\tema1.json;c:\...\tema5.json
///   flutter test test/tools/import_content_packs_tool_test.dart
void main() {
  test('importa packs OPOTEST_IMPORT sobre OPOTEST_DB_PATH', () async {
    final dbPath = Platform.environment['OPOTEST_DB_PATH'];
    final importList = Platform.environment['OPOTEST_IMPORT'];
    if (dbPath == null || importList == null) {
      return;
    }
    final file = File(dbPath);
    expect(file.existsSync(), isTrue, reason: 'No existe $dbPath');

    SharedPreferences.setMockInitialValues({});
    await AppDatabase.initFromFileForTest(file.absolute.path);
    addTearDown(AppDatabase.disposeForTest);

    final db = AppDatabase();
    final repo = ContentBackupRepositoryImpl(db);

    Future<int> countB2() async {
      final rows = await AppDatabase.db.query(
        'tests',
        where: 'title_id = ?',
        whereArgs: ['9151'],
      );
      return rows.length;
    }

    final beforeB2 = await countB2();
    for (final rawPath in importList.split(';')) {
      final path = rawPath.trim();
      if (path.isEmpty) continue;
      final pack = jsonDecode(await File(path).readAsString()) as Map<String, dynamic>;
      validateContentBackup(pack);
      await repo.importPayload(pack);
    }
    final afterB2 = await countB2();
    expect(
      afterB2 >= beforeB2,
      isTrue,
      reason: 'Tras importar refuerzos el Bloque 2 no debe perder tests (antes=$beforeB2 después=$afterB2)',
    );

    final c9281 = await AppDatabase.db.query('tests', where: 'chapter_id = ?', whereArgs: ['9281']);
    final c9294 = await AppDatabase.db.query('tests', where: 'chapter_id = ?', whereArgs: ['9294']);
    final c9291 = await AppDatabase.db.query('tests', where: 'chapter_id = ?', whereArgs: ['9291']);
    final c9295 = await AppDatabase.db.query('tests', where: 'chapter_id = ?', whereArgs: ['9295']);
    // ignore: avoid_print
    print(
      'OK import · Bloque2 tests=$afterB2 (Δ${afterB2 - beforeB2}) '
      '9281=${c9281.length} 9291=${c9291.length} 9294=${c9294.length} 9295=${c9295.length}',
    );
  }, skip: Platform.environment['OPOTEST_DB_PATH'] == null);
}