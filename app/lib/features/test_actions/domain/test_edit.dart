import '../../../models/question.dart';
import '../../custom_tests/domain/custom_question_draft.dart';

class TestEditValidationException implements Exception {
  TestEditValidationException(this.message);

  final String message;

  @override
  String toString() => message;
}

List<CustomQuestionDraft> questionDraftsFromTest(TestDefinition test) {
  return [
    for (var i = 0; i < test.questions.length; i++)
      CustomQuestionDraft(
        text: test.questions[i].text,
        answers: [for (var a = 0; a < 4; a++) a < test.questions[i].answers.length ? test.questions[i].answers[a] : ''],
        solution: test.questions[i].solution,
        clarificationHtml: test.questions[i].clarificationHtml,
        sourceHtml: test.questions[i].sourceHtml,
        originIndex: i,
      ),
  ];
}

List<Question> questionsFromDrafts(List<CustomQuestionDraft> drafts) {
  return [
    for (var i = 0; i < drafts.length; i++)
      Question(
        order: i + 1,
        text: drafts[i].text.trim(),
        answers: [for (final a in drafts[i].answers) a.trim()],
        solution: drafts[i].solution,
        clarificationHtml: drafts[i].clarificationHtml.trim(),
        sourceHtml: drafts[i].sourceHtml,
      ),
  ];
}

/// Más permisiva que la de tests propios: algunos packs importados traen
/// preguntas con menos de cuatro respuestas.
void validateEditedTest(String name, List<CustomQuestionDraft> questions) {
  if (name.trim().isEmpty) {
    throw TestEditValidationException('Indica un nombre para el test.');
  }
  if (questions.isEmpty) {
    throw TestEditValidationException('El test necesita al menos una pregunta.');
  }
  for (var i = 0; i < questions.length; i++) {
    final q = questions[i];
    final n = i + 1;
    if (q.text.trim().isEmpty) {
      throw TestEditValidationException('La pregunta $n necesita enunciado.');
    }
    final filled = q.answers.where((a) => a.trim().isNotEmpty).length;
    if (filled < 2) {
      throw TestEditValidationException('La pregunta $n necesita al menos dos respuestas.');
    }
    if (q.solution < 1 || q.solution > 4 || q.answers[q.solution - 1].trim().isEmpty) {
      throw TestEditValidationException('Marca una respuesta correcta con texto en la pregunta $n.');
    }
  }
}
