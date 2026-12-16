import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:opotest/database/app_database.dart';
import 'package:opotest/models/local_user.dart';
import 'package:opotest/models/question.dart';

import 'helpers/database_helper.dart';

void main() {
  group('Favoritos, ocultos y edición de tests', () {
    late AppDatabase db;
    late LocalUser user;

    setUp(() async {
      db = await setUpTestDatabase();
      user = LocalUser(id: 'user-1', name: 'Usuario', createdAt: DateTime.parse('2026-01-01T00:00:00'));
      await db.upsertUser(user);
    });

    tearDown(tearDownTestDatabase);

    Future<void> saveAttempt(String testId, Map<int, int> answers) {
      return db.saveAttempt(
        TestAttempt(
          id: 'attempt-$testId-${answers.length}',
          userId: user.id,
          testId: testId,
          testName: 'Test demo',
          finishedAt: DateTime.parse('2026-02-01T10:00:00'),
          durationSeconds: 60,
          netScore: 1,
          percentScore: 50,
          answers: answers,
          examSimulation: false,
          errorFormat: 0,
        ),
      );
    }

    test('los favoritos son por usuario y se pueden quitar', () async {
      final other = LocalUser(id: 'user-2', name: 'Otra', createdAt: DateTime(2026));
      await db.upsertUser(other);

      await db.setFavoriteTest(userId: user.id, testId: '1001', favorite: true);
      await db.setFavoriteTest(userId: user.id, testId: '1001', favorite: true);
      expect(await db.favoriteTestIds(user.id), {'1001'});
      expect(await db.favoriteTestIds(other.id), isEmpty);

      await db.setFavoriteTest(userId: user.id, testId: '1001', favorite: false);
      expect(await db.favoriteTestIds(user.id), isEmpty);
    });

    test('deleteUserData borra los favoritos del perfil', () async {
      await db.setFavoriteTest(userId: user.id, testId: '1001', favorite: true);
      await db.deleteUserData(user.id);
      expect(await db.favoriteTestIds(user.id), isEmpty);
    });

    test('un test oculto desaparece de listados, aleatorios y buscador', () async {
      await db.upsertOfficialTest(sampleTestJson(id: '1001'));
      await db.upsertOfficialTest(sampleTestJson(id: '1002'));
      await db.importLawIndex({
        'laws': [
          {'id': '10', 'code': 'L10', 'name_es': 'Ley', 'order': '1'},
        ],
        'qByLawNew': {
          '10': {
            'mainLevel': {
              'test': ['1001', '1002'],
            },
          },
        },
      });

      await db.hideTest('1001');

      expect(await db.hiddenTestIds(), {'1001'});
      expect(await db.testIdsForLawType('10', 'test'), ['1002']);
      expect(await db.testIdsForTitle('82', null), ['1002']);
      expect(await db.getAllTestIds(), ['1002']);
      expect((await db.getOfficialTestsMeta()).map((t) => t.id), ['1002']);
      expect((await db.testsWithPlace()).map((r) => r['id']), ['1002']);
      expect((await db.contentIdsGroupedByLaw())['10'], ['1002']);

      final hidden = await db.hiddenTestsWithPlace();
      expect(hidden.single['id'], '1001');
      expect(hidden.single['name'], 'Test demo');

      await db.unhideTest('1001');
      expect(await db.testIdsForLawType('10', 'test'), ['1001', '1002']);
    });

    test('saveEditedTest conserva campos desconocidos y el texto legal', () async {
      final json = sampleTestJson(id: '1001', questionCount: 2);
      final items = (json['test'] as Map)['q']['1'] as List;
      (items[0] as Map)['id_question'] = 'Q-1';
      ((items[0] as Map)['q'] as Map)['textSource_es'] = '<p>Art. 1</p>';
      await db.upsertOfficialTest(json);

      final def = (await db.getTest('1001'))!;
      final edited = def.questions.first;
      await db.saveEditedTest(
        testId: '1001',
        name: '  Test corregido ',
        questions: [
          Question(
            order: 1,
            text: 'Pregunta corregida',
            answers: edited.answers,
            solution: 3,
            clarificationHtml: 'Nota',
            sourceHtml: edited.sourceHtml,
          ),
        ],
        originIndices: const [0],
      );

      final row = await db.testDetailsRow('1001');
      expect(row!['name'], 'Test corregido');
      expect(row['edited'], 1);
      final payload = jsonDecode(row['payload'] as String) as Map<String, dynamic>;
      final saved = TestDefinition.rawQuestionItems(payload);
      expect(saved, hasLength(1));
      expect((saved.first as Map)['id_question'], 'Q-1');
      expect((saved.first as Map)['q']['textSource_es'], '<p>Art. 1</p>');

      final reloaded = (await db.getTest('1001'))!;
      expect(reloaded.name, 'Test corregido');
      expect(reloaded.questions.single.text, 'Pregunta corregida');
      expect(reloaded.questions.single.solution, 3);
    });

    test('saveEditedTest recoloca marcas y respuestas al borrar preguntas', () async {
      await db.upsertOfficialTest(sampleTestJson(id: '1001', questionCount: 3));
      await db.toggleMarkedQuestion(userId: user.id, testId: '1001', questionIndex: 0);
      await db.toggleMarkedQuestion(userId: user.id, testId: '1001', questionIndex: 2);
      await saveAttempt('1001', {0: 1, 1: 2, 2: 3});

      final def = (await db.getTest('1001'))!;
      await db.saveEditedTest(
        testId: '1001',
        name: def.name,
        questions: [def.questions[1], def.questions[2]],
        originIndices: const [1, 2],
      );

      expect(await db.markedQuestionIndices(user.id, '1001'), {1});
      final attempt = (await db.attemptsForUserModel(user.id, testId: '1001')).single;
      expect(attempt.answers, {0: 2, 1: 3});
    });

    test('reimportar un pack no pisa un test editado', () async {
      await db.upsertOfficialTest(sampleTestJson(id: '1001', name: 'Original'));
      final def = (await db.getTest('1001'))!;
      await db.saveEditedTest(
        testId: '1001',
        name: 'Mío',
        questions: def.questions,
        originIndices: List.generate(def.questions.length, (i) => i),
      );

      expect(await db.upsertOfficialTest(sampleTestJson(id: '1001', name: 'Original')), isFalse);
      expect(await db.getTestName('1001'), 'Mío');
    });

    test('purge_chapter_ids ignorado: conserva versión editada del test', () async {
      final json = sampleTestJson(id: '1001', name: 'Original');
      (json['test'] as Map)['idChapter'] = '500';
      await db.upsertOfficialTest(json);
      final def = (await db.getTest('1001'))!;
      await db.saveEditedTest(
        testId: '1001',
        name: 'Mío',
        questions: def.questions,
        originIndices: List.generate(def.questions.length, (i) => i),
      );

      await db.importContentSnapshot({
        'kind': 'content_pack',
        'purge_chapter_ids': ['500'],
        'laws': const [],
        'titles': const [],
        'tests': [
          {'id': '1001', 'source': 'official', 'payload': json},
        ],
      });

      expect(await db.getTestName('1001'), 'Mío');
    });

    test('la copia de contenido exporta y restaura ocultos y editados', () async {
      await db.upsertOfficialTest(sampleTestJson(id: '1001'));
      await db.upsertOfficialTest(sampleTestJson(id: '1002'));
      final def = (await db.getTest('1002'))!;
      await db.saveEditedTest(
        testId: '1002',
        name: 'Editado',
        questions: def.questions,
        originIndices: List.generate(def.questions.length, (i) => i),
      );
      await db.hideTest('1001');

      final snapshot = jsonDecode(jsonEncode(await db.exportContentSnapshot())) as Map<String, dynamic>;
      await setUpTestDatabase();
      await db.importContentSnapshot(snapshot);

      expect(await db.hiddenTestIds(), {'1001'});
      expect((await db.testDetailsRow('1002'))!['edited'], 1);
      expect(await db.getTestName('1002'), 'Editado');
    });

    test('la copia de progreso incluye favoritos', () async {
      await db.setFavoriteTest(userId: user.id, testId: '1001', favorite: true);
      final snapshot = jsonDecode(jsonEncode(await db.exportProgressSnapshot())) as Map<String, dynamic>;

      await setUpTestDatabase();
      await db.importProgressSnapshot(snapshot);
      expect(await db.favoriteTestIds(user.id), {'1001'});
    });
  });
}
