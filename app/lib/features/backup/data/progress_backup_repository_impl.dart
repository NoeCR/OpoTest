import 'dart:convert';

import '../../../database/app_database.dart';
import '../../../app_constants.dart';
import '../domain/backup_constants.dart';
import '../domain/backup_repository.dart';

class ProgressBackupRepositoryImpl implements ProgressBackupRepository {
  ProgressBackupRepositoryImpl(this._db);

  final AppDatabase _db;

  @override
  Future<Map<String, dynamic>> buildExportPayload({String? userId}) async {
    final snapshot = await _db.exportProgressSnapshot(userId: userId);
    final attempts = (snapshot['attempts'] as List)
        .map((row) => _normalizeAttempt(Map<String, dynamic>.from(row as Map)))
        .toList();
    final summary = _buildSummary(attempts);
    final byTest = _buildByTest(attempts);

    return {
      'app': AppConstants.id,
      'kind': progressBackupKind,
      'version': progressBackupVersion,
      'exported_at': DateTime.now().toIso8601String(),
      'users': snapshot['users'],
      if (userId == null) 'active_user_id': snapshot['active_user_id'],
      'summary': summary,
      'by_test': byTest,
      'attempts': attempts,
      'marked_questions': snapshot['marked_questions'] ?? [],
      'favorite_tests': snapshot['favorite_tests'] ?? [],
      'recovered_questions': snapshot['recovered_questions'] ?? [],
      'question_review_states': snapshot['question_review_states'] ?? [],
      if (snapshot['fails_cleared_at'] != null) 'fails_cleared_at': snapshot['fails_cleared_at'],
      if (snapshot['fails_cleared_at_by_user'] != null)
        'fails_cleared_at_by_user': snapshot['fails_cleared_at_by_user'],
    };
  }

  @override
  Future<ProgressImportResult> importPayload(
    Map<String, dynamic> payload, {
    bool replaceExistingUsers = false,
  }) async {
    final stats = await _db.importProgressSnapshot(
      payload,
      replaceExistingUsers: replaceExistingUsers,
    );
    return ProgressImportResult(
      users: stats['users'] ?? 0,
      attempts: stats['attempts'] ?? 0,
      missingTests: stats['missing_tests'] ?? 0,
    );
  }

  Map<String, dynamic> _normalizeAttempt(Map<String, dynamic> row) {
    Map<String, dynamic> answers = {};
    if (row['answers'] is Map) {
      answers = (row['answers'] as Map).map((k, v) => MapEntry(k.toString(), v));
    } else {
      try {
        final raw = jsonDecode(row['answers_json'] as String? ?? '{}') as Map<String, dynamic>;
        answers = raw.map((k, v) => MapEntry(k.toString(), v));
      } catch (_) {}
    }

    return {
      'id': row['id'],
      'user_id': row['user_id'],
      'test_id': row['test_id'],
      'test_name': row['test_name'],
      'finished_at': row['finished_at'],
      'duration_seconds': row['duration_seconds'],
      'net_score': row['net_score'],
      'percent_score': row['percent_score'],
      'exam_simulation': (row['exam_simulation'] as num?) == 1,
      'error_format': row['error_format'],
      'answers': answers,
    };
  }

  Map<String, dynamic> _buildSummary(List<Map<String, dynamic>> attempts) {
    if (attempts.isEmpty) {
      return {
        'total_attempts': 0,
        'unique_tests': 0,
        'average_percent': null,
        'best_percent': null,
        'last_attempt_at': null,
      };
    }

    final percents = attempts.map((a) => (a['percent_score'] as num?)?.toDouble() ?? 0).toList();
    final tests = attempts.map((a) => a['test_id']).toSet();
    return {
      'total_attempts': attempts.length,
      'unique_tests': tests.length,
      'average_percent': double.parse((percents.reduce((a, b) => a + b) / percents.length).toStringAsFixed(1)),
      'best_percent': percents.reduce((a, b) => a > b ? a : b).round(),
      'last_attempt_at': attempts.first['finished_at'],
    };
  }

  List<Map<String, dynamic>> _buildByTest(List<Map<String, dynamic>> attempts) {
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final a in attempts) {
      grouped.putIfAbsent(a['test_id'] as String, () => []).add(a);
    }

    final rows = grouped.entries.map((e) {
      final list = e.value;
      final percents = list.map((a) => (a['percent_score'] as num?)?.toDouble() ?? 0).toList();
      final avg = percents.reduce((a, b) => a + b) / percents.length;
      final best = percents.reduce((a, b) => a > b ? a : b);
      list.sort((a, b) => (b['finished_at'] as String).compareTo(a['finished_at'] as String));
      return {
        'test_id': e.key,
        'test_name': list.first['test_name'],
        'attempts': list.length,
        'avg_percent': double.parse(avg.toStringAsFixed(1)),
        'best_percent': best.round(),
        'last_finished_at': list.first['finished_at'],
      };
    }).toList();

    rows.sort((a, b) => (b['last_finished_at'] as String).compareTo(a['last_finished_at'] as String));
    return rows;
  }
}
