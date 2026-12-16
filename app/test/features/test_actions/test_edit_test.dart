import 'package:flutter_test/flutter_test.dart';
import 'package:opotest/features/custom_tests/domain/custom_question_draft.dart';
import 'package:opotest/features/test_actions/domain/test_edit.dart';
import 'package:opotest/models/question.dart';

void main() {
  const valid = CustomQuestionDraft(text: '¿Pregunta?', answers: ['A', 'B', 'C', ''], solution: 2);

  group('validateEditedTest', () {
    test('acepta preguntas con tres respuestas', () {
      expect(() => validateEditedTest('Test', [valid]), returnsNormally);
    });

    test('exige nombre y al menos una pregunta', () {
      expect(() => validateEditedTest('  ', [valid]), throwsA(isA<TestEditValidationException>()));
      expect(() => validateEditedTest('Test', []), throwsA(isA<TestEditValidationException>()));
    });

    test('rechaza solución apuntando a una respuesta vacía', () {
      final bad = valid.copyWith(solution: 4);
      expect(
        () => validateEditedTest('Test', [bad]),
        throwsA(isA<TestEditValidationException>().having((e) => e.message, 'message', contains('pregunta 1'))),
      );
    });

    test('rechaza preguntas con menos de dos respuestas', () {
      final bad = valid.copyWith(answers: ['A', '', '', '']);
      expect(() => validateEditedTest('Test', [bad]), throwsA(isA<TestEditValidationException>()));
    });
  });

  test('ida y vuelta conserva texto legal e índice de origen', () {
    const test = TestDefinition(
      id: '1',
      name: 'Demo',
      type: 'test',
      questions: [
        Question(order: 1, text: 'P1', answers: ['a', 'b'], solution: 1, clarificationHtml: ''),
        Question(
          order: 2,
          text: 'P2',
          answers: ['a', 'b', 'c', 'd'],
          solution: 3,
          clarificationHtml: 'nota',
          sourceHtml: '<p>Art. 2</p>',
        ),
      ],
    );

    final drafts = questionDraftsFromTest(test);
    expect(drafts.map((d) => d.originIndex), [0, 1]);
    expect(drafts.first.answers, ['a', 'b', '', '']);

    final edited = drafts[1].copyWith(text: ' P2 editada ');
    expect(edited.originIndex, 1);
    expect(edited.sourceHtml, '<p>Art. 2</p>');

    final questions = questionsFromDrafts([edited]);
    expect(questions.single.order, 1);
    expect(questions.single.text, 'P2 editada');
    expect(questions.single.sourceHtml, '<p>Art. 2</p>');
  });
}
