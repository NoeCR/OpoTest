import 'package:flutter_test/flutter_test.dart';
import 'package:opotest/database/app_database.dart';
import 'package:opotest/features/temario_actions/domain/temario_node_ref.dart';
import 'package:opotest/features/temario_actions/domain/temario_node_resolver.dart';
import 'package:opotest/models/local_user.dart';

import '../../helpers/database_helper.dart';

void main() {
  group('Favoritos y ocultar secciones del temario', () {
    late AppDatabase db;
    late LocalUser user;

    setUp(() async {
      db = await setUpTestDatabase();
      user = LocalUser(id: 'user-1', name: 'Usuario', createdAt: DateTime.parse('2026-01-01T00:00:00'));
      await db.upsertUser(user);
      await db.importTitle('1', {
        'title': {'id': '100', 'code': 'T1', 'name_es': 'Título uno', 'order': '1'},
        'arChapters': [
          {'id': '200', 'code': 'C1', 'name_es': 'Capítulo', 'order': '1'},
        ],
        'qByChapter': {
          '200': {'mainLevel': ['1001', '1002']},
        },
      });
      for (final id in ['1001', '1002']) {
        await db.upsertOfficialTest({
          'test': {
            'id': id,
            'name': 'Test $id',
            'type': 'test',
            'idLaw': '1',
            'idTitle': '100',
            'idChapter': '200',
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
      }
    });

    tearDown(() async {
      await tearDownTestDatabase();
    });

    test('favorito de capítulo y ocultar en bloque', () async {
      final ref = TemarioNodeRef.chapter(lawId: '1', titleId: '100', chapterId: '200');
      await db.setFavoriteTemarioNode(userId: user.id, nodeKey: ref.storageKey, favorite: true);
      expect(await db.favoriteTemarioNodeKeys(user.id), {ref.storageKey});

      final resolver = TemarioNodeResolver(db);
      final ids = await resolver.testIds(ref);
      expect(ids, hasLength(2));

      await db.hideTests(ids);
      expect(await db.hiddenTestIds(), ids.toSet());
    });

    test('editar etiquetas del capítulo en el payload', () async {
      await db.updateTemarioNodeLabels(
        titleId: '100',
        chapterId: '200',
        code: 'Cap-A',
        nameEs: 'Capítulo renombrado',
      );
      final payload = await db.getTitle('100');
      final chapters = payload!['arChapters'] as List;
      expect(chapters.first['code'], 'Cap-A');
    });
  });
}