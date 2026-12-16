import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:opotest/database/app_database.dart';
import 'package:opotest/features/backup/data/content_backup_repository_impl.dart';
import 'package:opotest/utils/exam_blocks.dart';
import 'package:opotest/utils/exam_final_catalog.dart';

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

    test('import pack asigna huérfanos a Bloque 1 y define Bloque 3 vacío', () async {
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

      const packPath =
          '../content-packs/davante/OpoTest-Bloque2-Test-General-Tema2-Final.json';
      final packFile = File(packPath);
      expect(packFile.existsSync(), isTrue, reason: packPath);
      final pack = jsonDecode(await packFile.readAsString()) as Map<String, dynamic>;

      await ContentBackupRepositoryImpl(db).importPayload(pack);

      final titleRow = await AppDatabase.db.query(
        'titles',
        where: 'id = ?',
        whereArgs: [ExamFinalCatalog.finalsTitleId],
      );
      final titlePayload = jsonDecode(titleRow.single['payload'] as String) as Map;
      final chapterIds = (titlePayload['arChapters'] as List)
          .map((e) => (e as Map)['id'].toString())
          .toList();
      expect(chapterIds, containsAll(['9161', '9162', '9163']));

      final b1 = await AppDatabase.db.query('tests', where: 'id = ?', whereArgs: ['92001']);
      expect(b1.single['chapter_id'], ExamFinalCatalog.block1ChapterId);

      final b2 = await AppDatabase.db.query('tests', where: 'id = ?', whereArgs: ['926200']);
      expect(b2.single['chapter_id'], ExamFinalCatalog.block2ChapterId);
      final payload = jsonDecode(b2.single['payload'] as String) as Map;
      final questions = (payload['test'] as Map)['q']['1'] as List;
      expect(questions, hasLength(60));
      final firstQ = (questions.first as Map)['q'] as Map;
      expect(firstQ['textClarification_es'], isNotEmpty);

      final examIds = await db.testIdsForLawType('62', 'exam');
      expect(examIds, containsAll(['92001', '926200']));

      final sections = await ExamBlockGrouping.sectionsForLaw(
        db: db,
        lawId: ExamFinalCatalog.davanteLawId,
        examIds: examIds,
      );
      expect(sections, isNotNull);
      expect(sections!.map((s) => s.key).toList(), [
        '9161',
        '9162',
        '9163',
        ExamBlockGrouping.fullSetKey,
      ]);
      expect(sections[2].isEmpty, isTrue);
      expect(sections.last.testIds, ['92001', '926200']);
    });

    test('no reasigna exámenes que ya tienen bloque', () async {
      await db.upsertOfficialTest({
        'test': {
          'id': '92002',
          'name': 'Ya en B2',
          'type': 'exam',
          'idLaw': '62',
          'idTitle': ExamFinalCatalog.finalsTitleId,
          'idChapter': ExamFinalCatalog.block2ChapterId,
          'q': {
            '1': [
              {
                'order': '1',
                'q': {
                  'text_es': 'P',
                  'answer1_es': 'A',
                  'answer2_es': 'B',
                  'answer3_es': 'C',
                  'answer4_es': 'D',
                  'solution': '2',
                },
              },
            ],
          },
        },
      });

      final pack = jsonDecode(
        await File('../content-packs/davante/OpoTest-Bloque2-Test-General-Tema2-Final.json')
            .readAsString(),
      ) as Map<String, dynamic>;
      await ContentBackupRepositoryImpl(db).importPayload(pack);

      final row = await AppDatabase.db.query('tests', where: 'id = ?', whereArgs: ['92002']);
      expect(row.single['chapter_id'], ExamFinalCatalog.block2ChapterId);
    });
  });
}