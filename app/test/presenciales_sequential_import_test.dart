import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:opotest/database/app_database.dart';
import 'package:opotest/features/backup/data/content_backup_repository_impl.dart';

import 'helpers/database_helper.dart';

void main() {
  group('imports presenciales secuenciales', () {
    late AppDatabase db;

    setUp(() async {
      db = await setUpTestDatabase();
      await db.importLawIndex({
        'laws': [
          {'id': '62', 'code': 'DAVANTE', 'name_es': 'DAVANTE', 'order': '32'},
        ],
        'qByLawNew': {'62': {}},
      });
    });

    test('Tema 3 + 5 + 6 + 7 no pierden capítulos previos', () async {
      final repo = ContentBackupRepositoryImpl(db);
      final root = Directory.current.path.contains('app')
          ? Directory('${Directory.current.path}/..')
          : Directory.current;
      final files = [
        root.path + Platform.pathSeparator + 'releases' + Platform.pathSeparator + 'OpoTest-Tema3-Presencial-DAVANTE.json',
        root.path + Platform.pathSeparator + 'releases' + Platform.pathSeparator + 'OpoTest-Tema5-Presencial-DAVANTE.json',
        root.path + Platform.pathSeparator + 'releases' + Platform.pathSeparator + 'OpoTest-Tema6-Presencial-DAVANTE.json',
        root.path + Platform.pathSeparator + 'releases' + Platform.pathSeparator + 'OpoTest-Tema7-Presencial-DAVANTE.json',
      ];
      for (final path in files) {
        final file = File(path);
        expect(file.existsSync(), isTrue, reason: path);
        final pack = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        await repo.importPayload(pack);
      }

      final row = await AppDatabase.db.query('titles', where: 'id = ?', whereArgs: ['9190']);
      final payload = jsonDecode(row.first['payload'] as String) as Map<String, dynamic>;
      final chapters = (payload['arChapters'] as List).map((e) => (e as Map)['id']).toList();
      expect(chapters, containsAll(['9193', '9195', '9196', '9197']));
      final qByChapter = payload['qByChapter'] as Map;
      expect((qByChapter['9193'] as Map)['mainLevel'], isNotEmpty);
      expect((qByChapter['9195'] as Map)['mainLevel'], isNotEmpty);
      expect((qByChapter['9196'] as Map)['mainLevel'], isNotEmpty);
      expect((qByChapter['9197'] as Map)['mainLevel'], isNotEmpty);
    });

    test('importTitle desde disco conserva capítulos ya importados', () async {
      final repo = ContentBackupRepositoryImpl(db);
      final root = Directory.current.path.contains('app')
          ? Directory('${Directory.current.path}/..')
          : Directory.current;
      for (final name in ['OpoTest-Tema3-Presencial-DAVANTE.json', 'OpoTest-Tema5-Presencial-DAVANTE.json']) {
        final file = File('${root.path}${Platform.pathSeparator}releases${Platform.pathSeparator}$name');
        await repo.importPayload(jsonDecode(await file.readAsString()) as Map<String, dynamic>);
      }

      await db.importTitle('62', {
        'title': {'id': '9190', 'idLaw': '62', 'code': 'Presenciales', 'order': '90', 'name_es': 'Presenciales'},
        'arChapters': [
          {'id': '9197', 'idTitle': '9190', 'code': 'Tema 7', 'order': '7', 'name_es': 'Solo Tema 7 en disco'},
        ],
        'qByTitle': {
          '9190': {'mainLevel': <String>[], 'subLevel': <String>[]},
        },
        'qByChapter': {
          '9197': {'mainLevel': ['91016'], 'subLevel': <String>[]},
        },
      });

      final row = await AppDatabase.db.query('titles', where: 'id = ?', whereArgs: ['9190']);
      final payload = jsonDecode(row.first['payload'] as String) as Map<String, dynamic>;
      final chapters = (payload['arChapters'] as List).map((e) => (e as Map)['id']).toList();
      expect(chapters, containsAll(['9193', '9195', '9197']));
      final qByChapter = payload['qByChapter'] as Map;
      expect((qByChapter['9193'] as Map)['mainLevel'], isNotEmpty);
      expect((qByChapter['9195'] as Map)['mainLevel'], isNotEmpty);
    });
  });
}
