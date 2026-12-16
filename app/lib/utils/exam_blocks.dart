import 'dart:convert';

import '../database/app_database.dart';
import 'qmap.dart';

/// Capítulo «Bloque N» dentro del título Exámenes finales.
class ExamBlockChapter {
  const ExamBlockChapter({
    required this.id,
    required this.label,
    required this.order,
  });

  final String id;
  final String label;
  final int order;
}

/// Agrupa exámenes (`type = exam`) por capítulo «Bloque N» del título Exámenes finales.
class ExamBlockSection {
  const ExamBlockSection({
    required this.key,
    required this.label,
    required this.testIds,
    this.subtitle,
    this.isEmpty = false,
  });

  final String key;
  final String label;
  final String? subtitle;
  final List<String> testIds;
  final bool isEmpty;

  int get count => testIds.length;
}

class ExamBlockGrouping {
  ExamBlockGrouping._();

  static const fullSetKey = 'exam_full_set';

  /// Capítulos cuyo `code` empieza por «Bloque», ordenados por `order`.
  static List<ExamBlockChapter> blockChaptersFromPayload(Map<String, dynamic> payload) {
    final list = mapsOf(payload['arChapters']);
    final out = <ExamBlockChapter>[];
    for (final ch in list) {
      final code = cleanText(ch['code']);
      if (!code.toLowerCase().startsWith('bloque')) continue;
      final id = ch['id']?.toString() ?? '';
      if (id.isEmpty) continue;
      out.add(
        ExamBlockChapter(
          id: id,
          label: code,
          order: int.tryParse(ch['order']?.toString() ?? '') ?? 0,
        ),
      );
    }
    out.sort((a, b) => a.order.compareTo(b.order));
    return out;
  }

  /// Secciones por bloque (incluye bloques vacíos) y «Conjunto completo» si hay tests.
  /// Sin estructura de ≥2 bloques → `null` (rejilla plana).
  static Future<List<ExamBlockSection>?> sectionsForLaw({
    required AppDatabase db,
    required String lawId,
    required List<String> examIds,
  }) async {
    final finalsTitle = await _findFinalsTitle(db, lawId);
    if (finalsTitle == null) return null;

    final chapters = blockChaptersFromPayload(finalsTitle.payload);
    if (chapters.length < 2) return null;

    final order = [for (final c in chapters) c.id];
    final labels = {for (final c in chapters) c.id: c.label};
    final byChapter = {for (final id in order) id: <String>[]};

    if (examIds.isNotEmpty) {
      final rows = await AppDatabase.db.query(
        'tests',
        columns: ['id', 'chapter_id', 'name'],
        where: 'id IN (${List.filled(examIds.length, '?').join(',')})',
        whereArgs: examIds,
      );
      final unassigned = <String>[];
      for (final row in rows) {
        final id = row['id'] as String;
        final chapterId = row['chapter_id']?.toString() ?? '';
        if (chapterId.isEmpty || !byChapter.containsKey(chapterId)) {
          unassigned.add(id);
        } else {
          byChapter[chapterId]!.add(id);
        }
      }
      if (unassigned.isNotEmpty && order.isNotEmpty) {
        byChapter[order.first]!.addAll(unassigned);
      }
    }

    final sections = <ExamBlockSection>[];
    for (final chapterId in order) {
      final ids = List<String>.from(byChapter[chapterId] ?? []);
      sections.add(
        ExamBlockSection(
          key: chapterId,
          label: labels[chapterId] ?? chapterId,
          subtitle: ids.isEmpty
              ? 'Sin exámenes aún'
              : '${ids.length} examen${ids.length == 1 ? '' : 'es'}',
          testIds: ids,
          isEmpty: ids.isEmpty,
        ),
      );
    }

    final allOrdered = <String>[
      for (final section in sections)
        if (!section.isEmpty) ...section.testIds,
    ];
    if (allOrdered.isNotEmpty) {
      final withTests = sections.where((s) => !s.isEmpty).toList();
      sections.add(
        ExamBlockSection(
          key: fullSetKey,
          label: 'Conjunto completo',
          subtitle: fullSetSubtitle(
            blockSections: withTests,
            totalExams: allOrdered.length,
          ),
          testIds: allOrdered,
        ),
      );
    }

    return sections;
  }

  static String fullSetSubtitle({
    required List<ExamBlockSection> blockSections,
    required int totalExams,
  }) {
    final labels = [for (final s in blockSections) s.label];
    final blockPart = labels.isEmpty ? 'todos los bloques' : labels.join(', ');
    return '${totalExams == 1 ? '1 examen' : '$totalExams exámenes'} · $blockPart';
  }

  static Future<_FinalsTitle?> _findFinalsTitle(AppDatabase db, String lawId) async {
    final titles = await db.getTitlesForLaw(lawId);
    for (final row in titles) {
      Map<String, dynamic>? payload;
      try {
        payload = jsonDecode(row['payload'] as String) as Map<String, dynamic>;
      } catch (_) {
        continue;
      }
      final code = cleanText(asStringMap(payload['title'])?['code'] ?? row['code']);
      final name = cleanText(asStringMap(payload['title'])?['name_es'] ?? row['name']);
      final looksFinals = code.toLowerCase().contains('exámenes finales') ||
          code.toLowerCase().contains('examenes finales') ||
          name.toLowerCase().contains('exámenes finales');
      final blockChapters = blockChaptersFromPayload(payload);
      if (looksFinals || blockChapters.length >= 2) {
        return _FinalsTitle(id: row['id'] as String, payload: payload);
      }
    }
    return null;
  }
}

class _FinalsTitle {
  const _FinalsTitle({required this.id, required this.payload});

  final String id;
  final Map<String, dynamic> payload;
}