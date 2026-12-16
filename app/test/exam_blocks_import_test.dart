import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:opotest/database/app_database.dart';
import 'package:opotest/features/backup/data/content_backup_repository_impl.dart';
import 'package:opotest/utils/exam_blocks.dart';

import 'helpers/database_helper.dart';

void main() {
  group('Exámenes finales por bloque', () {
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

    tearDown(() async {
      await tearDownTestDatabase();
    });

    test('import pack asigna exámenes huérfanos a Bloque 1 y agrupa UI', () async {
      await db.upsertOfficialTest({
        'test': {
          'id': '92001',
          'name': 'Test general tema 1',
          'type': 'exam',
          'idLaw': '62',
          'idTitle': '',
          'idChapter': '',
          'index': '1',
          'q': {
            '1': [
              {
                'order': '1',
                'q': {
                  'text_es': 'P1',
                  'answer1_es': 'A',
                  'answer2_es': 'B',
                  'answer3_es': 'C',
                  'answer4_es': 'D',
                  'solution': '1',
                },
              },
            ],
          },
        },
      });

      final packPath =
          '../content-packs/davante/OpoTest-Bloque2-Test-General-Tema2-Final.json';
      final packFile = File(packPath);
      expect(packFile.existsSync(), isTrue, reason: packPath);
      final pack = jsonDecode(await packFile.readAsString()) as Map<String, dynamic>;

      await ContentBackupRepositoryImpl(db).importPayload(pack);

      final b1 = await AppDatabase.db.query(
        'tests',
        where: 'id = ?',
        whereArgs: ['92001'],
      );
      expect(b1.single['chapter_id'], '9161');

      final b2 = await AppDatabase.db.query(
        'tests',
        where: 'id = ?',
        whereArgs: ['926200'],
      );
      expect(b2.single['chapter_id'], '9162');
      final payload = jsonDecode(b2.single['payload'] as String) as Map;
      final questions = (payload['test'] as Map)['q']['1'] as List;
      expect(questions, hasLength(60));

      final examIds = await db.testIdsForLawType('62', 'exam');
      expect(examIds, containsAll(['92001', '926200']));

      final sections = await ExamBlockGrouping.sectionsForLaw(
        db: db,
        lawId: '62',
        examIds: examIds,
      );
      expect(sections, isNotNull);
      expect(sections!.map((s) => s.key), contains('9161'));
      expect(sections.map((s) => s.key), contains('9162'));
      expect(sections.map((s) => s.key), contains(ExamBlockGrouping.fullSetKey));
      final full = sections.firstWhere((s) => s.key == ExamBlockGrouping.fullSetKey);
      expect(full.testIds, ['92001', '926200']);
    });
  });
}