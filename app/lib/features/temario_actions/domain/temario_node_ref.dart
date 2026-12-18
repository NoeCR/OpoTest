/// Referencia a un nodo del temario (título, capítulo o sección) para favoritos y acciones.
enum TemarioNodeKind { title, chapter, section, examBlock, examFullSet }

class TemarioNodeRef {
  const TemarioNodeRef({
    required this.kind,
    required this.lawId,
    required this.titleId,
    this.chapterId,
    this.sectionId,
  });

  final TemarioNodeKind kind;
  final String lawId;
  final String titleId;
  final String? chapterId;
  final String? sectionId;

  String get storageKey {
    return switch (kind) {
      TemarioNodeKind.title => 't|$lawId|$titleId',
      TemarioNodeKind.chapter => 'c|$lawId|$titleId|${chapterId ?? ''}',
      TemarioNodeKind.section => 's|$lawId|$titleId|${chapterId ?? ''}|${sectionId ?? ''}',
      TemarioNodeKind.examBlock => 'b|$lawId|$titleId|${chapterId ?? ''}',
      TemarioNodeKind.examFullSet => 'f|$lawId',
    };
  }

  static TemarioNodeRef? parseKey(String key) {
    final parts = key.split('|');
    if (parts.length < 2) return null;
    return switch (parts[0]) {
      't' when parts.length >= 3 => TemarioNodeRef(
          kind: TemarioNodeKind.title,
          lawId: parts[1],
          titleId: parts[2],
        ),
      'c' when parts.length >= 4 => TemarioNodeRef(
          kind: TemarioNodeKind.chapter,
          lawId: parts[1],
          titleId: parts[2],
          chapterId: parts[3],
        ),
      's' when parts.length >= 5 => TemarioNodeRef(
          kind: TemarioNodeKind.section,
          lawId: parts[1],
          titleId: parts[2],
          chapterId: parts[3],
          sectionId: parts[4],
        ),
      'b' when parts.length >= 4 => TemarioNodeRef(
          kind: TemarioNodeKind.examBlock,
          lawId: parts[1],
          titleId: parts[2],
          chapterId: parts[3],
        ),
      'f' when parts.length >= 2 => TemarioNodeRef(
          kind: TemarioNodeKind.examFullSet,
          lawId: parts[1],
          titleId: '',
        ),
      _ => null,
    };
  }

  factory TemarioNodeRef.title({required String lawId, required String titleId}) =>
      TemarioNodeRef(kind: TemarioNodeKind.title, lawId: lawId, titleId: titleId);

  factory TemarioNodeRef.chapter({
    required String lawId,
    required String titleId,
    required String chapterId,
  }) =>
      TemarioNodeRef(
        kind: TemarioNodeKind.chapter,
        lawId: lawId,
        titleId: titleId,
        chapterId: chapterId,
      );

  factory TemarioNodeRef.section({
    required String lawId,
    required String titleId,
    required String chapterId,
    required String sectionId,
  }) =>
      TemarioNodeRef(
        kind: TemarioNodeKind.section,
        lawId: lawId,
        titleId: titleId,
        chapterId: chapterId,
        sectionId: sectionId,
      );

  factory TemarioNodeRef.examBlock({
    required String lawId,
    required String titleId,
    required String blockChapterId,
  }) =>
      TemarioNodeRef(
        kind: TemarioNodeKind.examBlock,
        lawId: lawId,
        titleId: titleId,
        chapterId: blockChapterId,
      );

  factory TemarioNodeRef.examFullSet({required String lawId}) => TemarioNodeRef(
        kind: TemarioNodeKind.examFullSet,
        lawId: lawId,
        titleId: '',
      );
}