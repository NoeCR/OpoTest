import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:opotest/database/app_database.dart';
import 'package:opotest/features/backup/data/content_backup_repository_impl.dart';
import 'package:opotest/features/backup/data/progress_backup_repository_impl.dart';
import 'package:opotest/features/backup/domain/backup_validation.dart';

/// Exporta JSON importables desde una copia de `opotest.db` (p. ej. tablet).
///
///   OPOTEST_DB_PATH=c:\...\opotest.db
///   OPOTEST_OUTPUT_DIR=c:\...\backup
///   flutter test test/tools/export_tablet_db_tool_test.dart
void main() {
  test('exporta content y progress desde OPOTEST_DB_PATH', () async {
    final dbPath = Platform.environment['OPOTEST_DB_PATH'];
    final outDir = Platform.environment['OPOTEST_OUTPUT_DIR'];
    if (dbPath == null || outDir == null) {
      return;
    }
    final file = File(dbPath);
    expect(file.existsSync(), isTrue, reason: 'No existe $dbPath');

    SharedPreferences.setMockInitialValues({});
    await AppDatabase.initFromFileForTest(file.absolute.path);
    addTearDown(AppDatabase.disposeForTest);

    final db = AppDatabase();
    final content = await ContentBackupRepositoryImpl(db).buildExportPayload();
    validateContentBackup(content);
    final progress = await ProgressBackupRepositoryImpl(db).buildExportPayload();

    final dir = Directory(outDir)..createSync(recursive: true);
    await File('${dir.path}/OpoTest-content-tablet-backup.json').writeAsString(
      const JsonEncoder.withIndent('  ').convert(content),
    );
    await File('${dir.path}/OpoTest-progress-tablet-backup.json').writeAsString(
      const JsonEncoder.withIndent('  ').convert(progress),
    );
    // ignore: avoid_print
    print('OK $outDir');
  }, skip: Platform.environment['OPOTEST_DB_PATH'] == null);
}