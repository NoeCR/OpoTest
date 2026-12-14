class Question {
  final int order;
  final String text;
  final List<String> answers;
  final int solution;
  final String clarificationHtml;
  /// Extracto normativo del que sale la respuesta (HTML).
  final String sourceHtml;
  /// Origen en el temario, si la pregunta se clonó a un test sintético.
  final String? sourceTestId;
  final int? sourceQuestionIndex;

  const Question({
    required this.order,
    required this.text,
    required this.answers,
    required this.solution,
    required this.clarificationHtml,
    this.sourceHtml = '',
    this.sourceTestId,
    this.sourceQuestionIndex,
  });

  bool get hasStudyMaterial =>
      clarificationHtml.trim().isNotEmpty || sourceHtml.trim().isNotEmpty;

  /// HTML para la hoja de estudio: nota + texto legal si existe.
  String get studyHtml {
    final note = clarificationHtml.trim();
    final source = sourceHtml.trim();
    if (source.isEmpty) return note;
    if (note.isEmpty) return '<h3>Texto legal</h3>$source';
    return '$note<h3>Texto legal</h3>$source';
  }

  factory Question.fromApiMap(Map<String, dynamic> item) {
    final q = item['q'] as Map<String, dynamic>? ?? {};
    return Question(
      order: int.tryParse(item['order']?.toString() ?? '') ?? 0,
      text: q['text_es']?.toString() ?? '',
      answers: [
        q['answer1_es']?.toString() ?? '',
        q['answer2_es']?.toString() ?? '',
        q['answer3_es']?.toString() ?? '',
        q['answer4_es']?.toString() ?? '',
      ],
      solution: int.tryParse(q['solution']?.toString() ?? '') ?? 0,
      clarificationHtml: q['textClarification_es']?.toString() ?? '',
      sourceHtml: q['textSource_es']?.toString() ?? '',
      sourceTestId: item['source_test_id']?.toString(),
      sourceQuestionIndex: int.tryParse(item['source_question_index']?.toString() ?? ''),
    );
  }

  Map<String, dynamic> toApiMap() => {
        'order': '$order',
        'q': {
          'text_es': text,
          'answer1_es': answers.isNotEmpty ? answers[0] : '',
          'answer2_es': answers.length > 1 ? answers[1] : '',
          'answer3_es': answers.length > 2 ? answers[2] : '',
          'answer4_es': answers.length > 3 ? answers[3] : '',
          'solution': '$solution',
          'textClarification_es': clarificationHtml,
          if (sourceHtml.trim().isNotEmpty) 'textSource_es': sourceHtml,
        },
        if (sourceTestId != null) 'source_test_id': sourceTestId,
        if (sourceQuestionIndex != null) 'source_question_index': sourceQuestionIndex,
      };
}

class OriginAnswer {
  const OriginAnswer({
    required this.testId,
    required this.questionIndex,
    required this.correct,
  });

  final String testId;
  final int questionIndex;
  final bool correct;
}

/// Aciertos y fallos de preguntas clonadas, para actualizar la lista de fallos.
List<OriginAnswer> originAnswersFrom({
  required List<Question> questions,
  required Map<int, int> answers,
}) {
  final out = <OriginAnswer>[];
  for (var i = 0; i < questions.length; i++) {
    final q = questions[i];
    final testId = q.sourceTestId;
    final index = q.sourceQuestionIndex;
    if (testId == null || testId.isEmpty || index == null) continue;
    final answer = answers[i];
    if (answer == null || answer == 0) continue;
    out.add(
      OriginAnswer(
        testId: testId,
        questionIndex: index,
        correct: answer == q.solution,
      ),
    );
  }
  return out;
}

class TestDefinition {
  final String id;
  final String name;
  final String type;
  final List<Question> questions;

  const TestDefinition({
    required this.id,
    required this.name,
    required this.type,
    required this.questions,
  });

  /// Orden canónico: todas las preguntas bajo la clave `"1"`.
  /// Algunos packs legacy usan una clave numérica por pregunta (`"1"`…`"n"`).
  static List<dynamic> _questionsListFromRawQ(dynamic rawQ) {
    if (rawQ is List && rawQ.length > 1) {
      return rawQ[1] as List? ?? [];
    }
    if (rawQ is! Map) {
      return [];
    }
    final map = Map<dynamic, dynamic>.from(rawQ);
    final numericKeys = map.keys
        .map((k) => int.tryParse(k.toString()))
        .whereType<int>()
        .toList()
      ..sort();
    if (numericKeys.length > 1) {
      final merged = <dynamic>[];
      for (final k in numericKeys) {
        final part = map[k.toString()] as List? ?? map[k] as List? ?? [];
        merged.addAll(part);
      }
      return merged;
    }
    return map['1'] as List? ?? map[1] as List? ?? [];
  }

  /// Preguntas en bruto del JSON, en el mismo orden que [questions].
  static List<dynamic> rawQuestionItems(Map<String, dynamic> json) {
    final test = json['test'] as Map<String, dynamic>? ?? {};
    return _questionsListFromRawQ(test['q']);
  }

  factory TestDefinition.fromApiJson(Map<String, dynamic> json) {
    final test = json['test'] as Map<String, dynamic>? ?? {};
    final list = _questionsListFromRawQ(test['q']);
    return TestDefinition(
      id: test['id']?.toString() ?? '',
      name: test['name']?.toString() ?? 'Test',
      type: test['type']?.toString() ?? 'test',
      questions: list.map((e) => Question.fromApiMap(e as Map<String, dynamic>)).toList(),
    );
  }

  /// JSON compatible con [fromApiJson], para persistir tests sintéticos o oficiales.
  Map<String, dynamic> toApiJson() => {
        'error': 0,
        'test': {
          'id': id,
          'name': name,
          'type': type,
          'q': {
            '1': questions.map((q) => q.toApiMap()).toList(),
          },
        },
      };
}
