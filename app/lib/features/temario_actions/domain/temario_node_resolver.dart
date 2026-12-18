import '../../../database/app_database.dart';
import '../../../utils/exam_blocks.dart';
import '../../../utils/qmap.dart';
import 'temario_node_ref.dart';

class TemarioNodeSummary {
  const TemarioNodeSummary({
    required this.label,
    required this.place,
    required this.testCount,
  });

  final String label;
  final String place;
  final int testCount;
}

/// Resuelve tests y etiquetas de un nodo del temario.
class TemarioNodeResolver {
  const TemarioNodeResolver(this.db);

  final AppDatabase db;

  Future<List<String>> testIds(TemarioNodeRef ref) async {
    switch (ref.kind) {
      case TemarioNodeKind.title:
        final payload = await db.getTitle(ref.titleId);
        return db.testIdsForTitle(ref.titleId, payload);
      case TemarioNodeKind.chapter:
      case TemarioNodeKind.examBlock:
        final chapterId = ref.chapterId ?? '';
        final payload = await db.getTitle(ref.titleId);
        return db.testIdsForChapter(chapterId, payload);
      case TemarioNodeKind.section:
        final chapterId = ref.chapterId ?? '';
        final sectionId = ref.sectionId ?? '';
        final chapterPayload = await db.getChapterPayload(ref.lawId, ref.titleId, chapterId) ??
            await db.getTitle(ref.titleId);
        return db.testIdsForSection(sectionId, chapterPayload);
      case TemarioNodeKind.examFullSet:
        final examRows = await AppDatabase.db.query(
          'tests',
          columns: ['id'],
          where: 'law_id = ? AND type = ?',
          whereArgs: [ref.lawId, 'exam'],
        );
        final examIds = [for (final r in examRows) r['id'] as String];
        final sections = await ExamBlockGrouping.sectionsForLaw(
          db: db,
          lawId: ref.lawId,
          examIds: examIds,
        );
        final ids = <String>[];
        for (final section in sections ?? const <ExamBlockSection>[]) {
          if (section.key == ExamBlockGrouping.fullSetKey) {
            ids.addAll(section.testIds);
          }
        }
        return db.withoutHiddenTests(ids);
    }
  }

  Future<TemarioNodeSummary> summary(TemarioNodeRef ref) async {
    final lawRows = await db.getLaws();
    Map<String, dynamic>? law;
    for (final row in lawRows) {
      if (row['id']?.toString() == ref.lawId) {
        law = row;
        break;
      }
    }
    final lawCode = law?['code']?.toString() ?? ref.lawId;

    if (ref.kind == TemarioNodeKind.examFullSet) {
      final ids = await testIds(ref);
      return TemarioNodeSummary(
        label: 'Conjunto completo',
        place: lawCode,
        testCount: ids.length,
      );
    }

    final payload = await db.getTitle(ref.titleId);
    final titleMap = asStringMap(payload?['title']);
    final titleName = cleanText(titleMap?['name_es']).isNotEmpty
        ? cleanText(titleMap?['name_es'])
        : cleanText(titleMap?['code']);

    String label = titleName;
    final placeParts = <String>[lawCode];
    if (titleName.isNotEmpty) placeParts.add(titleName);

    if (ref.kind == TemarioNodeKind.chapter || ref.kind == TemarioNodeKind.examBlock) {
      final chapterId = ref.chapterId ?? '';
      final chapters = mapsOf(payload?['arChapters']);
      final chapter = chapters.cast<Map<String, dynamic>?>().firstWhere(
            (c) => c?['id']?.toString() == chapterId,
            orElse: () => null,
          );
      final code = cleanText(chapter?['code']);
      final name = cleanText(chapter?['name_es']);
      label = code.isNotEmpty ? code : name;
      if (name.isNotEmpty && name != label) placeParts.add(name);
    }

    if (ref.kind == TemarioNodeKind.section) {
      final sectionId = ref.sectionId ?? '';
      final sections = mapsOf(payload?['arSections']);
      final section = sections.cast<Map<String, dynamic>?>().firstWhere(
            (s) => s?['id']?.toString() == sectionId,
            orElse: () => null,
          );
      final code = cleanText(section?['code']);
      final name = cleanText(section?['name_es']);
      label = code.isNotEmpty ? code : name;
      if (name.isNotEmpty && name != label) placeParts.add(name);
    }

    final ids = await testIds(ref);
    return TemarioNodeSummary(
      label: label.isEmpty ? 'Sección' : label,
      place: placeParts.join(' · '),
      testCount: ids.length,
    );
  }
}