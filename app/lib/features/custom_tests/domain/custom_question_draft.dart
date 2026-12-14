class CustomQuestionDraft {
  const CustomQuestionDraft({
    this.text = '',
    this.answers = const ['', '', '', ''],
    this.solution = 1,
    this.clarificationHtml = '',
    this.sourceHtml = '',
    this.originIndex,
  });

  final String text;
  final List<String> answers;
  final int solution;
  final String clarificationHtml;

  /// Texto legal de la pregunta original; el editor no lo muestra pero se conserva.
  final String sourceHtml;

  /// Posición de la pregunta en el test antes de editarlo; `null` si es nueva.
  final int? originIndex;

  CustomQuestionDraft copyWith({
    String? text,
    List<String>? answers,
    int? solution,
    String? clarificationHtml,
  }) {
    return CustomQuestionDraft(
      text: text ?? this.text,
      answers: answers ?? List<String>.from(this.answers),
      solution: solution ?? this.solution,
      clarificationHtml: clarificationHtml ?? this.clarificationHtml,
      sourceHtml: sourceHtml,
      originIndex: originIndex,
    );
  }

  static CustomQuestionDraft empty() => const CustomQuestionDraft();
}
