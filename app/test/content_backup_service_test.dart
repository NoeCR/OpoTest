import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:opotest/database/app_database.dart';
import 'package:opotest/features/backup/application/content_backup_service.dart';
import 'package:opotest/features/backup/data/content_backup_repository_impl.dart';
import 'package:opotest/features/backup/domain/backup_constants.dart';
import 'package:opotest/features/custom_tests/domain/custom_question_draft.dart';
import 'package:opotest/features/custom_tests/domain/custom_test_draft.dart';
import 'package:opotest/features/custom_tests/data/custom_test_payload_builder.dart';

import 'helpers/database_helper.dart';

void main() {
  group('ContentBackupService', () {
    late AppDatabase db;
    late ContentBackupService service;
    late Directory tempDir;

    setUp(() async {
      db = await setUpTestDatabase();
      service = ContentBackupService(ContentBackupRepositoryImpl(db));
      tempDir = await Directory.systemTemp.createTemp('opotest_content_backup_');

      await db.importLawIndex({
        'laws': [
          {'id': '10', 'code': 'CE', 'name_es': 'Constitución', 'order': '1'},
        ],
        'qByLawNew': {'10': {}},
      });
      await db.upsertOfficialTest(sampleTestJson(id: '1001', lawId: '10'));
    });

    tearDown(() async {
      await tearDownTestDatabase();
      if (tempDir.existsSync()) await tempDir.delete(recursive: true);
    });

    test('export e import restauran tests oficiales y custom', () async {
      const builder = CustomTestPayloadBuilder();
      await db.upsertCustomTest(
        builder.build(
          testId: 'custom_1',
          draft: const CustomTestDraft(
            lawId: '10',
            lawCode: 'CE',
            lawName: 'Constitución',
            name: 'Propio',
            questions: [
              CustomQuestionDraft(
                text: 'P',
                answers: ['A', 'B', 'C', 'D'],
                solution: 1,
              ),
            ],
          ),
        ),
      );

      final exported = await service.export(targetDir: tempDir);
      expect(exported.stats['tests_official'], 1);
      expect(exported.stats['tests_custom'], 1);

      await db.deleteCustomTest('custom_1');
      await AppDatabase.db.delete('tests', where: 'id = ?', whereArgs: ['1001']);
      expect(await db.countTests(), 0);

      final payload = jsonDecode(await File(exported.filePath).readAsString()) as Map<String, dynamic>;
      expect(payload['kind'], contentBackupKind);

      final imported = await ContentBackupRepositoryImpl(db).importPayload(payload);
      expect(imported.testsOfficial, 1);
      expect(imported.testsCustom, 1);
      expect(await db.countTests(), 2);
    });

    test('un content_pack fusiona q_by_law sin borrar el resto', () async {
      await db.setSyncMeta(
        'q_by_law',
        jsonEncode({
          '10': {
            'mainLevel': {'test': ['1001']},
          },
        }),
      );

      final pack = {
        'app': 'opotest',
        'kind': contentPackKind,
        'version': 1,
        'laws': [
          {
            'id': '62',
            'code': 'T4-DAVANTE',
            'name': 'Tema 4 Davante',
            'order_idx': 32,
            'payload': {'id': '62', 'code': 'T4-DAVANTE', 'name_es': 'Tema 4 Davante'},
          },
        ],
        'titles': <Map<String, dynamic>>[],
        'tests': [
          {
            'id': '90001',
            'law_id': '62',
            'title_id': '9001',
            'source': 'official',
            'type': 'test',
            'index_num': 1,
            'payload': sampleTestJson(id: '90001', lawId: '62', titleId: '9001'),
          },
        ],
        'sync_meta': {
          'q_by_law': {
            '62': {
              'mainLevel': {'test': <String>[]},
              'subLevel': ['90001'],
            },
          },
        },
      };

      await ContentBackupRepositoryImpl(db).importPayload(pack);
      final qByLaw = jsonDecode((await db.getSyncMeta('q_by_law'))!) as Map<String, dynamic>;
      expect(qByLaw.containsKey('10'), isTrue);
      expect(qByLaw.containsKey('62'), isTrue);
      expect(await db.countTests(), 2);
    });

    test('merge une mainLevel del título sin borrar tests previos', () async {
      await db.importLawIndex({
        'laws': [
          {'id': '62', 'code': 'DAVANTE', 'name_es': 'DAVANTE', 'order': '32'},
        ],
        'qByLawNew': {'62': {}},
      });
      await AppDatabase.db.insert('titles', {
        'id': '9190',
        'law_id': '62',
        'code': 'Presenciales',
        'name': 'Presenciales',
        'order_idx': 90,
        'payload': jsonEncode({
          'title': {'id': '9190', 'idLaw': '62'},
          'qByTitle': {
            '9190': {
              'mainLevel': ['91001', '91005'],
              'subLevel': [],
            },
          },
        }),
      });
      await db.upsertOfficialTest(sampleTestJson(id: '91001', lawId: '62', titleId: '9190'));
      await db.upsertOfficialTest(sampleTestJson(id: '91007', lawId: '62', titleId: '9190'));

      final pack = {
        'app': 'opotest',
        'kind': 'content_backup',
        'version': 1,
        'merge': true,
        'laws': [
          {
            'id': '62',
            'code': 'DAVANTE',
            'name': 'DAVANTE',
            'order_idx': 32,
            'payload': {'id': '62', 'code': 'DAVANTE'},
          },
        ],
        'titles': [
          {
            'id': '9190',
            'law_id': '62',
            'code': 'Presenciales',
            'name': 'Presenciales',
            'order_idx': 90,
            'payload': {
              'title': {'id': '9190', 'idLaw': '62', 'name_es': 'Presenciales'},
              'qByTitle': {
                '9190': {
                  'mainLevel': ['91007'],
                  'subLevel': [],
                },
              },
            },
          },
        ],
        'tests': [
          {
            'id': '91007',
            'law_id': '62',
            'title_id': '9190',
            'source': 'official',
            'payload': sampleTestJson(id: '91007', lawId: '62', titleId: '9190'),
          },
        ],
      };

      await ContentBackupRepositoryImpl(db).importPayload(pack);
      final row = await AppDatabase.db.query('titles', where: 'id = ?', whereArgs: ['9190']);
      final payload = jsonDecode(row.first['payload'] as String) as Map<String, dynamic>;
      final main = (payload['qByTitle'] as Map)['9190']['mainLevel'] as List;
      expect(main, containsAll(['91001', '91005', '91007']));
      expect(main, hasLength(3));
    });

    test('merge conserva tests si mainLevel estaba guardado como mapa', () async {
      await db.importLawIndex({
        'laws': [
          {'id': '62', 'code': 'DAVANTE', 'name_es': 'DAVANTE', 'order': '32'},
        ],
        'qByLawNew': {'62': {}},
      });
      await AppDatabase.db.insert('titles', {
        'id': '9190',
        'law_id': '62',
        'code': 'Presenciales',
        'name': 'Presenciales',
        'order_idx': 90,
        'payload': jsonEncode({
          'title': {'id': '9190', 'idLaw': '62'},
          'qByTitle': {
            '9190': {
              'mainLevel': {
                'test': ['91001', '91005'],
              },
              'subLevel': [],
            },
          },
        }),
      });

      final pack = {
        'app': 'opotest',
        'kind': 'content_backup',
        'version': 1,
        'merge': true,
        'laws': [
          {
            'id': '62',
            'code': 'DAVANTE',
            'name': 'DAVANTE',
            'order_idx': 32,
            'payload': {'id': '62', 'code': 'DAVANTE'},
          },
        ],
        'titles': [
          {
            'id': '9190',
            'law_id': '62',
            'payload': {
              'title': {'id': '9190', 'idLaw': '62'},
              'qByTitle': {
                '9190': {
                  'mainLevel': ['91011'],
                  'subLevel': [],
                },
              },
            },
          },
        ],
        'tests': <Map<String, dynamic>>[],
      };

      await ContentBackupRepositoryImpl(db).importPayload(pack);
      final row = await AppDatabase.db.query('titles', where: 'id = ?', whereArgs: ['9190']);
      final payload = jsonDecode(row.first['payload'] as String) as Map<String, dynamic>;
      final main = (payload['qByTitle'] as Map)['9190']['mainLevel'] as List;
      expect(main, ['91001', '91005', '91011']);
    });

    test('purge_law_ids borra la ley antigua antes de importar', () async {
      await db.importLawIndex({
        'laws': [
          {'id': '62', 'code': 'T4-DAVANTE', 'name_es': 'Vieja', 'order': '32'},
        ],
        'qByLawNew': {'62': {}},
      });
      await db.upsertOfficialTest(sampleTestJson(id: '90001', lawId: '62', titleId: '9001'));
      await AppDatabase.db.insert('titles', {
        'id': '9001',
        'law_id': '62',
        'code': 'BLOQUE 1',
        'name': 'Viejo bloque',
        'order_idx': 1,
        'payload': '{}',
      });

      final pack = {
        'app': 'opotest',
        'kind': 'content_backup',
        'version': 1,
        'merge': true,
        'purge_law_ids': ['62'],
        'laws': [
          {
            'id': '62',
            'code': 'DAVANTE',
            'name': 'DAVANTE',
            'order_idx': 32,
            'payload': {'id': '62', 'code': 'DAVANTE'},
          },
        ],
        'titles': [
          {
            'id': '9101',
            'law_id': '62',
            'code': 'Tema 1',
            'name': 'Tema 1',
            'order_idx': 1,
            'payload': {
              'title': {'id': '9101', 'idLaw': '62', 'name_es': 'Tema 1'},
              'qByTitle': {
                '9101': {
                  'mainLevel': ['91001'],
                  'subLevel': [],
                },
              },
            },
          },
        ],
        'tests': [
          {
            'id': '91001',
            'law_id': '62',
            'title_id': '9101',
            'source': 'official',
            'payload': sampleTestJson(id: '91001', lawId: '62', titleId: '9101'),
          },
        ],
      };

      await ContentBackupRepositoryImpl(db).importPayload(pack);
      expect(await db.getTest('90001'), isNull);
      expect(await db.getTest('91001'), isNotNull);
      final oldTitles = await AppDatabase.db.query('titles', where: 'id = ?', whereArgs: ['9001']);
      expect(oldTitles, isEmpty);
    });

    test('purge conserva los tests ya añadidos en Presenciales', () async {
      await db.importLawIndex({
        'laws': [
          {'id': '62', 'code': 'DAVANTE', 'name_es': 'DAVANTE', 'order': '32'},
        ],
        'qByLawNew': {'62': {}},
      });
      await AppDatabase.db.insert('titles', {
        'id': '9190',
        'law_id': '62',
        'code': 'Presenciales',
        'name': 'Presenciales',
        'order_idx': 90,
        'payload': jsonEncode({
          'title': {'id': '9190', 'idLaw': '62'},
          'qByTitle': {
            '9190': {
              'mainLevel': ['91001', '91007'],
              'subLevel': [],
            },
          },
        }),
      });
      await AppDatabase.db.insert('titles', {
        'id': '9001',
        'law_id': '62',
        'code': 'BLOQUE 1',
        'name': 'Viejo bloque',
        'order_idx': 101,
        'payload': jsonEncode({
          'title': {'id': '9001', 'idLaw': '62'},
          'qByTitle': {
            '9001': {
              'mainLevel': ['90001'],
              'subLevel': [],
            },
          },
        }),
      });
      await db.upsertOfficialTest(sampleTestJson(id: '91001', lawId: '62', titleId: '9190'));
      await db.upsertOfficialTest(sampleTestJson(id: '91007', lawId: '62', titleId: '9190'));
      await db.upsertOfficialTest(sampleTestJson(id: '90001', lawId: '62', titleId: '9001'));

      final pack = {
        'app': 'opotest',
        'kind': 'content_backup',
        'version': 1,
        'merge': true,
        'purge_law_ids': ['62'],
        'laws': [
          {
            'id': '62',
            'code': 'DAVANTE',
            'name': 'DAVANTE',
            'order_idx': 32,
            'payload': {'id': '62', 'code': 'DAVANTE'},
          },
        ],
        'titles': [
          {
            'id': '9190',
            'law_id': '62',
            'code': 'Presenciales',
            'name': 'Presenciales',
            'order_idx': 90,
            'payload': {
              'title': {'id': '9190', 'idLaw': '62', 'name_es': 'Presenciales'},
              'qByTitle': {
                '9190': {
                  'mainLevel': ['91001'],
                  'subLevel': [],
                },
              },
            },
          },
          {
            'id': '9001',
            'law_id': '62',
            'code': '',
            'name': '',
            'order_idx': 101,
            'payload': {
              'title': {'id': '9001', 'idLaw': '62', 'name_es': ''},
              'qByTitle': {
                '9001': {
                  'mainLevel': <String>[],
                  'subLevel': <String>[],
                },
              },
            },
          },
        ],
        'tests': [
          {
            'id': '91001',
            'law_id': '62',
            'title_id': '9190',
            'source': 'official',
            'payload': sampleTestJson(id: '91001', lawId: '62', titleId: '9190'),
          },
        ],
      };

      await ContentBackupRepositoryImpl(db).importPayload(pack);
      final row = await AppDatabase.db.query('titles', where: 'id = ?', whereArgs: ['9190']);
      final payload = jsonDecode(row.first['payload'] as String) as Map<String, dynamic>;
      final main = (payload['qByTitle'] as Map)['9190']['mainLevel'] as List;
      expect(main, ['91001', '91007']);
      expect(await db.getTest('91007'), isNotNull);
      expect(await db.getTest('91001'), isNotNull);
      expect(await db.getTest('90001'), isNull);
      final retired = await AppDatabase.db.query('titles', where: 'id = ?', whereArgs: ['9001']);
      final retiredPayload = jsonDecode(retired.first['payload'] as String) as Map<String, dynamic>;
      final retiredMain = (retiredPayload['qByTitle'] as Map)['9001']['mainLevel'] as List;
      expect(retiredMain, isEmpty);
    });

    test('merge une capítulos de Presenciales sin borrar los de otros temas', () async {
      await db.importLawIndex({
        'laws': [
          {'id': '62', 'code': 'DAVANTE', 'name_es': 'DAVANTE', 'order': '32'},
        ],
        'qByLawNew': {'62': {}},
      });
      await AppDatabase.db.insert('titles', {
        'id': '9190',
        'law_id': '62',
        'code': 'Presenciales',
        'name': 'Presenciales',
        'order_idx': 90,
        'payload': jsonEncode({
          'title': {'id': '9190', 'idLaw': '62'},
          'arChapters': [
            {'id': '9193', 'idTitle': '9190', 'code': 'Tema 3', 'order': '3', 'name_es': 'Gobierno'},
          ],
          'qByTitle': {
            '9190': {'mainLevel': <String>[], 'subLevel': <String>[]},
          },
          'qByChapter': {
            '9193': {
              'mainLevel': ['91009'],
              'subLevel': <String>[],
            },
          },
        }),
      });

      final pack = {
        'app': 'opotest',
        'kind': 'content_backup',
        'version': 1,
        'merge': true,
        'laws': [
          {
            'id': '62',
            'code': 'DAVANTE',
            'name': 'DAVANTE',
            'order_idx': 32,
            'payload': {'id': '62', 'code': 'DAVANTE'},
          },
        ],
        'titles': [
          {
            'id': '9190',
            'law_id': '62',
            'code': 'Presenciales',
            'name': 'Presenciales',
            'order_idx': 90,
            'payload': {
              'title': {'id': '9190', 'idLaw': '62', 'name_es': 'Presenciales'},
              'arChapters': [
                {'id': '9195', 'idTitle': '9190', 'code': 'Tema 5', 'order': '5', 'name_es': 'Igualdad'},
              ],
              'qByTitle': {
                '9190': {'mainLevel': <String>[], 'subLevel': <String>[]},
              },
              'qByChapter': {
                '9195': {
                  'mainLevel': ['91007'],
                  'subLevel': <String>[],
                },
              },
            },
          },
        ],
        'tests': [
          {
            'id': '91007',
            'law_id': '62',
            'title_id': '9190',
            'source': 'official',
            'payload': sampleTestJson(id: '91007', lawId: '62', titleId: '9190'),
          },
        ],
      };

      await ContentBackupRepositoryImpl(db).importPayload(pack);
      final row = await AppDatabase.db.query('titles', where: 'id = ?', whereArgs: ['9190']);
      final payload = jsonDecode(row.first['payload'] as String) as Map<String, dynamic>;
      final chapters = (payload['arChapters'] as List).map((e) => (e as Map)['id']).toList();
      expect(chapters, ['9193', '9195']);
      final qByChapter = payload['qByChapter'] as Map;
      expect((qByChapter['9193'] as Map)['mainLevel'], ['91009']);
      expect((qByChapter['9195'] as Map)['mainLevel'], ['91007']);
    });

    test('replace_on_import en el pack ya no sustituye Presenciales (siempre merge)', () async {
      await db.importLawIndex({
        'laws': [
          {'id': '62', 'code': 'DAVANTE', 'name_es': 'DAVANTE', 'order': '32'},
        ],
        'qByLawNew': {'62': {}},
      });
      await AppDatabase.db.insert('titles', {
        'id': '9190',
        'law_id': '62',
        'code': 'Presenciales',
        'name': 'Presenciales',
        'order_idx': 90,
        'payload': jsonEncode({
          'title': {'id': '9190', 'idLaw': '62'},
          'arChapters': [
            {'id': '9191', 'idTitle': '9190', 'code': 'Tema 1', 'order': '1'},
            {'id': '9193', 'idTitle': '9190', 'code': 'Tema 3', 'order': '3'},
          ],
          'qByTitle': {
            '9190': {'mainLevel': <String>[], 'subLevel': <String>[]},
          },
          'qByChapter': {
            '9191': {'mainLevel': ['91001'], 'subLevel': <String>[]},
            '9193': {'mainLevel': ['91003', '91009'], 'subLevel': <String>[]},
          },
        }),
      });

      final pack = {
        'app': 'opotest',
        'kind': 'content_backup',
        'version': 1,
        'merge': true,
        'laws': [
          {
            'id': '62',
            'code': 'DAVANTE',
            'name': 'DAVANTE',
            'order_idx': 32,
            'payload': {'id': '62', 'code': 'DAVANTE'},
          },
        ],
        'titles': [
          {
            'id': '9190',
            'law_id': '62',
            'code': 'Presenciales',
            'name': 'Presenciales',
            'order_idx': 90,
            'payload': {
              'replace_on_import': true,
              'title': {'id': '9190', 'idLaw': '62', 'name_es': 'Presenciales'},
              'arChapters': [
                {'id': '9193', 'idTitle': '9190', 'code': 'Tema 3', 'order': '3'},
                {'id': '9195', 'idTitle': '9190', 'code': 'Tema 5', 'order': '5'},
              ],
              'qByTitle': {
                '9190': {'mainLevel': <String>[], 'subLevel': <String>[]},
              },
              'qByChapter': {
                '9193': {'mainLevel': ['91009'], 'subLevel': <String>[]},
                '9195': {'mainLevel': ['91007'], 'subLevel': <String>[]},
              },
            },
          },
        ],
        'tests': <Map<String, dynamic>>[],
      };

      await ContentBackupRepositoryImpl(db).importPayload(pack);
      final row = await AppDatabase.db.query('titles', where: 'id = ?', whereArgs: ['9190']);
      final payload = jsonDecode(row.first['payload'] as String) as Map<String, dynamic>;
      final chapters = (payload['arChapters'] as List).map((e) => (e as Map)['id']).toList();
      expect(chapters, containsAll(['9191', '9193', '9195']));
      final qByChapter = payload['qByChapter'] as Map;
      expect((qByChapter['9191'] as Map)['mainLevel'], ['91001']);
      expect((qByChapter['9193'] as Map)['mainLevel'], containsAll(['91003', '91009']));
      expect((qByChapter['9195'] as Map)['mainLevel'], ['91007']);
    });

    test('cuatro imports parciales Tema 8 dejan los cuatro tests en qByTitle', () async {
      await db.importLawIndex({
        'laws': [
          {'id': '62', 'code': 'DAVANTE', 'name_es': 'DAVANTE', 'order': '32'},
        ],
        'qByLawNew': {'62': {}},
      });

      const title9108 = {
        'id': '9108',
        'law_id': '62',
        'code': 'Tema 8',
        'name': 'Acceso electrónico',
        'order_idx': 8,
      };
      const allIds = ['91017', '91018', '91019', '91020'];

      for (final testId in allIds) {
        final pack = {
          'app': 'opotest',
          'kind': 'content_backup',
          'version': 1,
          'merge': true,
          'laws': [
            {
              'id': '62',
              'code': 'DAVANTE',
              'name': 'DAVANTE',
              'order_idx': 32,
              'payload': {'id': '62', 'code': 'DAVANTE'},
            },
          ],
          'titles': [
            {
              ...title9108,
              'payload': {
                'title': {'id': '9108', 'idLaw': '62', 'code': 'Tema 8'},
                'arChapters': <Map<String, dynamic>>[],
                'qByTitle': {
                  '9108': {
                    'mainLevel': [testId],
                    'subLevel': <String>[],
                  },
                },
                'qByChapter': <String, dynamic>{},
              },
            },
          ],
          'tests': [
            {
              'id': testId,
              'law_id': '62',
              'title_id': '9108',
              'source': 'official',
              'payload': sampleTestJson(id: testId, lawId: '62', titleId: '9108'),
            },
          ],
        };
        await ContentBackupRepositoryImpl(db).importPayload(pack);
      }

      final row = await AppDatabase.db.query('titles', where: 'id = ?', whereArgs: ['9108']);
      final payload = jsonDecode(row.first['payload'] as String) as Map<String, dynamic>;
      final main = (payload['qByTitle'] as Map)['9108']['mainLevel'] as List;
      expect(main, containsAll(allIds));
      expect(main, hasLength(4));

      final visible = await db.testIdsForTitle('9108', payload);
      expect(visible, containsAll(allIds));
    });

    test('purge_chapter_ids en el pack ya no borra tests del capítulo', () async {
      await db.importLawIndex({
        'laws': [
          {'id': '62', 'code': 'DAVANTE', 'name_es': 'DAVANTE', 'order': '32'},
        ],
        'qByLawNew': {'62': {}},
      });
      await AppDatabase.db.insert('titles', {
        'id': '9151',
        'law_id': '62',
        'code': 'Bloque 2',
        'name': 'Bloque 2',
        'order_idx': 11,
        'payload': jsonEncode({
          'title': {'id': '9151', 'idLaw': '62'},
          'arChapters': [
            {'id': '9281', 'idTitle': '9151', 'code': 'Tema 1', 'order': '1'},
            {'id': '9291', 'idTitle': '9151', 'code': 'Tema 1 Refuerzo', 'order': '2'},
          ],
          'qByTitle': {
            '9151': {'mainLevel': <String>[], 'subLevel': <String>[]},
          },
          'qByChapter': {
            '9281': {'mainLevel': ['92001'], 'subLevel': <String>[]},
            '9291': {'mainLevel': ['921901', '921902'], 'subLevel': <String>[]},
          },
        }),
      });
      for (final entry in [
        ('92001', '9281'),
        ('921901', '9291'),
        ('921902', '9291'),
      ]) {
        await AppDatabase.db.insert('tests', {
          'id': entry.$1,
          'law_id': '62',
          'title_id': '9151',
          'chapter_id': entry.$2,
          'section_id': '0',
          'article_id': '0',
          'name': entry.$1,
          'type': 'test',
          'source': 'official',
          'index_num': 0,
          'payload': jsonEncode(sampleTestJson(id: entry.$1, lawId: '62', titleId: '9151')),
        });
      }

      final pack = {
        'app': 'opotest',
        'kind': 'content_backup',
        'version': 1,
        'merge': true,
        'purge_chapter_ids': ['9291'],
        'laws': [
          {
            'id': '62',
            'code': 'DAVANTE',
            'name': 'DAVANTE',
            'order_idx': 32,
            'payload': {'id': '62', 'code': 'DAVANTE'},
          },
        ],
        'titles': [
          {
            'id': '9151',
            'law_id': '62',
            'code': 'Bloque 2',
            'name': 'Bloque 2',
            'order_idx': 11,
            'payload': {
              'replace_on_import': true,
              'title': {'id': '9151', 'idLaw': '62'},
              'arChapters': [
                {'id': '9281', 'idTitle': '9151', 'code': 'Tema 1', 'order': '1'},
                {'id': '9291', 'idTitle': '9151', 'code': 'Tema 1 Refuerzo', 'order': '2'},
              ],
              'qByTitle': {
                '9151': {'mainLevel': <String>[], 'subLevel': <String>[]},
              },
              'qByChapter': {
                '9281': {'mainLevel': ['92001'], 'subLevel': <String>[]},
                '9291': {'mainLevel': <String>[], 'subLevel': <String>[]},
              },
            },
          },
        ],
        'tests': [
          {
            'id': '92001',
            'law_id': '62',
            'title_id': '9151',
            'chapter_id': '9281',
            'source': 'official',
            'payload': sampleTestJson(id: '92001', lawId: '62', titleId: '9151'),
          },
        ],
      };

      await ContentBackupRepositoryImpl(db).importPayload(pack);
      final refuerzo = await AppDatabase.db.query('tests', where: 'chapter_id = ?', whereArgs: ['9291']);
      expect(refuerzo.length, 2);
      final row = await AppDatabase.db.query('titles', where: 'id = ?', whereArgs: ['9151']);
      final payload = jsonDecode(row.first['payload'] as String) as Map<String, dynamic>;
      final qByChapter = payload['qByChapter'] as Map;
      expect((qByChapter['9281'] as Map)['mainLevel'], ['92001']);
    });

    test('merge parcial refuerzo Bloque 2 sin replace_on_import conserva academia', () async {
      await db.importLawIndex({
        'laws': [
          {'id': '62', 'code': 'DAVANTE', 'name_es': 'DAVANTE', 'order': '32'},
        ],
        'qByLawNew': {'62': {}},
      });
      await AppDatabase.db.insert('titles', {
        'id': '9151',
        'law_id': '62',
        'code': 'Bloque 2',
        'name': 'Bloque 2',
        'order_idx': 11,
        'payload': jsonEncode({
          'title': {'id': '9151', 'idLaw': '62'},
          'arChapters': [
            {'id': '9281', 'idTitle': '9151', 'code': 'Tema 1', 'order': '1'},
            {'id': '9282', 'idTitle': '9151', 'code': 'Tema 2', 'order': '2'},
            {'id': '9291', 'idTitle': '9151', 'code': 'Tema 1 Refuerzo', 'order': '10'},
          ],
          'qByTitle': {
            '9151': {'mainLevel': <String>[], 'subLevel': <String>[]},
          },
          'qByChapter': {
            '9281': {'mainLevel': ['92001'], 'subLevel': <String>[]},
            '9282': {'mainLevel': ['92004'], 'subLevel': <String>[]},
            '9291': {'mainLevel': <String>[], 'subLevel': <String>[]},
          },
        }),
      });
      for (final entry in [
        ('92001', '9281'),
        ('92004', '9282'),
      ]) {
        await AppDatabase.db.insert('tests', {
          'id': entry.$1,
          'law_id': '62',
          'title_id': '9151',
          'chapter_id': entry.$2,
          'section_id': '0',
          'article_id': '0',
          'name': entry.$1,
          'type': 'test',
          'source': 'official',
          'index_num': 0,
          'payload': jsonEncode(sampleTestJson(id: entry.$1, lawId: '62', titleId: '9151')),
        });
      }

      final pack = {
        'app': 'opotest',
        'kind': 'content_backup',
        'version': 1,
        'merge': true,
        'laws': [
          {
            'id': '62',
            'code': 'DAVANTE',
            'name': 'DAVANTE',
            'order_idx': 32,
            'payload': {'id': '62', 'code': 'DAVANTE'},
          },
        ],
        'titles': [
          {
            'id': '9151',
            'law_id': '62',
            'code': 'Bloque 2',
            'name': 'Bloque 2',
            'order_idx': 11,
            'payload': {
              'title': {'id': '9151', 'idLaw': '62'},
              'arChapters': [
                {'id': '9291', 'idTitle': '9151', 'code': 'Tema 1 Refuerzo', 'order': '10'},
              ],
              'qByTitle': {
                '9151': {'mainLevel': <String>[], 'subLevel': <String>[]},
              },
              'qByChapter': {
                '9291': {'mainLevel': ['92090'], 'subLevel': <String>[]},
              },
            },
          },
        ],
        'tests': [
          {
            'id': '92090',
            'law_id': '62',
            'title_id': '9151',
            'chapter_id': '9291',
            'source': 'official',
            'payload': sampleTestJson(id: '92090', lawId: '62', titleId: '9151'),
          },
        ],
      };

      await ContentBackupRepositoryImpl(db).importPayload(pack);
      final row = await AppDatabase.db.query('titles', where: 'id = ?', whereArgs: ['9151']);
      final payload = jsonDecode(row.first['payload'] as String) as Map<String, dynamic>;
      final chapters = (payload['arChapters'] as List).map((e) => (e as Map)['id']).toList();
      expect(chapters, containsAll(['9281', '9282', '9291']));
      final qByChapter = payload['qByChapter'] as Map;
      expect((qByChapter['9281'] as Map)['mainLevel'], ['92001']);
      expect((qByChapter['9282'] as Map)['mainLevel'], ['92004']);
      expect((qByChapter['9291'] as Map)['mainLevel'], ['92090']);
      final tema2 = await AppDatabase.db.query('tests', where: 'id = ?', whereArgs: ['92004']);
      expect(tema2, isNotEmpty);
    });
  });
}
