import 'dart:convert';

import '../database/app_database.dart';
import 'qmap.dart';

/// Agrupa exámenes (`type = exam`) por capítulo «Bloque N» del título Exámenes finales.
class ExamBlockSection {
  const ExamBlockSection({
    required this.key,
    required this.label,
    required this.testIds,
    this.subtitle,
  });

  final String key;
  final String label;
  final String? subtitle;
  final List<String> testIds;

  int get count => testIds.length;
}

class ExamBlockGrouping {
  ExamBlockGrouping._();

  static const fullSetKey = 'exam_full_set';

  /// Devuelve secciones ordenadas si hay al menos dos bloques con tests; si no, `null` (UI plana).
  static Future<List<ExamBlockSection>?> sectionsForLaw({
    required AppDatabase db,
    required String lawId,
    required List<String> examIds,
  }) async {
    if (examIds.length < 2) return null;

    final finalsTitle = await _findFinalsTitle(db, lawId);
    if (finalsTitle == null) return null;

    final chapters = _orderedBlockChapters(finalsTitle.payload);
    if (chapters.length < 2) return null;

    final labels = {for (final c in chapters) c.id: c.label};
    final order = [for (final c in chapters) c.id];

    final rows = await AppDatabase.db.query(
      'tests',
      columns: ['id', 'chapter_id', 'name'],
      where: 'id IN (${List.filled(examIds.length, '?').join(',')})',
      whereArgs: examIds,
    );
    final byChapter = <String, List<String>>{};
    final unassigned = <String>[];
    for (final row in rows) {
      final id = row['id'] as String;
      final chapterId = row['chapter_id']?.toString() ?? '';
      if (chapterId.isEmpty || !labels.containsKey(chapterId)) {
        unassigned.add(id);
      } else {
        byChapter.putIfAbsent(chapterId, () => []).add(id);
      }
    }

    if (unassigned.isNotEmpty && order.isNotEmpty) {
      byChapter.putIfAbsent(order.first, () => []).addAll(unassigned);
    }

    final sections = <ExamBlockSection>[];
    for (final chapterId in order) {
      final ids = byChapter[chapterId];
      if (ids == null || ids.isEmpty) continue;
      sections.add(
        ExamBlockSection(
          key: chapterId,
          label: labels[chapterId] ?? chapterId,
          subtitle: '${ids.length} examen${ids.length == 1 ? '' : 'es'}',
          testIds: ids,
        ),
      );
    }

    if (sections.length < 2) return null;

    final allOrdered = <String>[
      for (final section in sections) ...section.testIds,
    ];
    sections.add(
      ExamBlockSection(
        key: fullSetKey,
        label: 'Conjunto completo',
        subtitle: '${allOrdered.length} exámenes · Bloque 1 y Bloque 2',
        testIds: allOrdered,
      ),
    );

    return sections;
  }

  static Future<_FinalsTitle?> _findFinalsTitle(AppDatabase db, String lawId) async {
    final titles = await db.getTitlesForLaw(lawId);
    for (final row in titles) {
      final id = row['id'] as String;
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
      final blockChapters = _orderedBlockChapters(payload);
      if (looksFinals || blockChapters.length >= 2) {
        return _FinalsTitle(id: id, payload: payload);
      }
    }
    return null;
  }

  static List<_BlockChapter> _orderedBlockChapters(Map<String, dynamic> payload) {
    final list = mapsOf(payload['arChapters']);
    final out = <_BlockChapter>[];
    for (final ch in list) {
      final code = cleanText(ch['code']);
      if (!code.toLowerCase().startsWith('bloque')) continue;
      final id = ch['id']?.toString() ?? '';
      if (id.isEmpty) continue;
      out.add(
        _BlockChapter(
          id: id,
          label: code,
          order: int.tryParse(ch['order']?.toString() ?? '') ?? 0,
        ),
      );
    }
    out.sort((a, b) => a.order.compareTo(b.order));
    return out;
  }
}

class _FinalsTitle {
  const _FinalsTitle({required this.id, required this.payload});

  final String id;
  final Map<String, dynamic> payload;
}

class _BlockChapter {
  const _BlockChapter({required this.id, required this.label, required this.order});

  final String id;
  final String label;
  final int order;
}