import 'package:flutter_test/flutter_test.dart';
import 'package:opotest/database/app_database.dart';
import 'package:opotest/utils/exam_blocks.dart';
import 'package:opotest/utils/exam_final_catalog.dart';

import 'helpers/database_helper.dart';

Map<String, dynamic> _finalsPayload({List<Map<String, dynamic>>? extraChapters}) {
  final chapters = [
    {'id': '9161', 'code': 'Bloque 1', 'order': '1'},
    {'id': '9162', 'code': 'Bloque 2', 'order': '2'},
    {'id': '9163', 'code': 'Bloque 3', 'order': '3'},
    if (extraChapters != null) ...extraChapters,
  ];
  return {
    'title': {'id': '9160', 'code': 'Exámenes finales'},
    'arChapters': chapters,
  };
}

void main() {
  group('ExamBlockGrouping.parse', () {
    test('blockChaptersFromPayload ordena por order', () {
      final payload = {
        'arChapters': [
          {'id': '9163', 'code': 'Bloque 3', 'order': '3'},
          {'id': '9161', 'code': 'Bloque 1', 'order': '1'},
          {'id': '9162', 'code': 'Bloque 2', 'order': '2'},
          {'id': '9999', 'code': 'Otro', 'order': '9'},
        ],
      };
      final blocks = ExamBlockGrouping.blockChaptersFromPayload(payload);
      expect(blocks.map((b) => b.id), ['9161', '9162', '9163']);
    });

    test('fullSetSubtitle lista bloques con tests', () {
      final subtitle = ExamBlockGrouping.fullSetSubtitle(
        blockSections: const [
          ExamBlockSection(key: '9161', label: 'Bloque 1', testIds: ['a']),
          ExamBlockSection(key: '9162', label: 'Bloque 2', testIds: ['b', 'c']),
        ],
        totalExams: 3,
      );
      expect(subtitle, '3 exámenes · Bloque 1, Bloque 2');
    });
  });

  group('ExamBlockGrouping.sectionsForLaw', () {
    late AppDatabase db;

    setUp(() async {
      db = await setUpTestDatabase();
      await db.importTitle('62', _finalsPayload());
    });

    tearDown(() async {
      await tearDownTestDatabase();
    });

    test('incluye bloques vacíos y conjunto completo', () async {
      await db.upsertOfficialTest({
        'test': {
          'id': '92001',
          'name': 'E1',
          'type': 'exam',
          'idLaw': '62',
          'idTitle': ExamFinalCatalog.finalsTitleId,
          'idChapter': ExamFinalCatalog.block1ChapterId,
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
                  'solution': '1',
                },
              },
            ],
          },
        },
      });
      await db.upsertOfficialTest({
        'test': {
          'id': '926200',
          'name': 'E2',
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
                  'solution': '1',
                },
              },
            ],
          },
        },
      });

      final examIds = await db.testIdsForLawType('62', 'exam');
      final sections = await ExamBlockGrouping.sectionsForLaw(
        db: db,
        lawId: '62',
        examIds: examIds,
      );
      expect(sections, isNotNull);
      expect(sections!.length, 4); // B1, B2, B3 vacío, conjunto
      expect(sections[0].key, '9161');
      expect(sections[0].testIds, ['92001']);
      expect(sections[1].testIds, ['926200']);
      expect(sections[2].key, '9163');
      expect(sections[2].isEmpty, isTrue);
      expect(sections[3].key, ExamBlockGrouping.fullSetKey);
      expect(sections[3].testIds, ['92001', '926200']);
      expect(sections[3].subtitle, contains('Bloque 1, Bloque 2'));
      expect(sections[3].subtitle, isNot(contains('Bloque 1 y Bloque 2')));
    });

    test('un solo examen huérfano cae en el primer bloque', () async {
      await db.upsertOfficialTest({
        'test': {
          'id': '93001',
          'name': 'Huérfano',
          'type': 'exam',
          'idLaw': '62',
          'idChapter': '',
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
                  'solution': '1',
                },
              },
            ],
          },
        },
      });

      final sections = await ExamBlockGrouping.sectionsForLaw(
        db: db,
        lawId: '62',
        examIds: ['93001'],
      );
      expect(sections, isNotNull);
      expect(sections!.first.testIds, ['93001']);
      expect(sections[2].isEmpty, isTrue);
    });
  });

  group('ExamFinalCatalog', () {
    test('chapterIdForBlock sigue 9160+N', () {
      expect(ExamFinalCatalog.chapterIdForBlock(1), '9161');
      expect(ExamFinalCatalog.chapterIdForBlock(4), '9164');
    });
  });
}