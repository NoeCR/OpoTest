/// Convención DAVANTE: título Exámenes finales y capítulos «Bloque N».
abstract final class ExamFinalCatalog {
  static const davanteLawId = '62';

  /// Título raíz bajo DAVANTE (`titles.id`).
  static const finalsTitleId = '9160';

  /// Capítulos reservados (añadir en `arChapters` / `qByChapter` del título).
  static const block1ChapterId = '9161';
  static const block2ChapterId = '9162';
  static const block3ChapterId = '9163';

  /// `9161` = Bloque 1, `9162` = Bloque 2, … (base fijo `9160` + número de bloque).
  static String chapterIdForBlock(int blockNumber) => '${9160 + blockNumber}';

  static bool isBlockChapterCode(String code) =>
      code.trim().toLowerCase().startsWith('bloque');
}