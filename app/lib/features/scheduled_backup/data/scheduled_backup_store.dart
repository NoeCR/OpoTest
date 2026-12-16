import 'package:shared_preferences/shared_preferences.dart';

import '../domain/scheduled_backup_config.dart';

class ScheduledBackupStore {
  static const _keyDirectory = 'scheduled_backup_dir';

  static String _key(BackupKind kind, String field) => 'scheduled_backup_${kind.name}_$field';

  Future<String?> directory() async {
    final prefs = await SharedPreferences.getInstance();
    final value = (prefs.getString(_keyDirectory) ?? '').trim();
    return value.isEmpty ? null : value;
  }

  Future<void> setDirectory(String? path) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = (path ?? '').trim();
    if (trimmed.isEmpty) {
      await prefs.remove(_keyDirectory);
    } else {
      await prefs.setString(_keyDirectory, trimmed);
    }
  }

  Future<BackupKindConfig> config(BackupKind kind) async {
    final prefs = await SharedPreferences.getInstance();
    final fallback = defaultBackupConfigs[kind]!;
    final keep = prefs.getInt(_key(kind, 'keep'));
    return BackupKindConfig(
      period: BackupPeriod.fromName(prefs.getString(_key(kind, 'period')), fallback.period),
      keep: keep != null && keep > 0 ? keep : fallback.keep,
    );
  }

  Future<void> setConfig(BackupKind kind, BackupKindConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(kind, 'period'), config.period.name);
    await prefs.setInt(_key(kind, 'keep'), config.keep);
  }

  Future<BackupRunStatus> status(BackupKind kind) async {
    final prefs = await SharedPreferences.getInstance();
    DateTime? date(String field) => DateTime.tryParse(prefs.getString(_key(kind, field)) ?? '');
    return BackupRunStatus(
      lastRunAt: date('last_run'),
      lastFilePath: prefs.getString(_key(kind, 'last_file')),
      lastError: prefs.getString(_key(kind, 'last_error')),
      lastErrorAt: date('last_error_at'),
    );
  }

  Future<void> recordSuccess(BackupKind kind, DateTime at, String filePath) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(kind, 'last_run'), at.toIso8601String());
    await prefs.setString(_key(kind, 'last_file'), filePath);
    await prefs.remove(_key(kind, 'last_error'));
    await prefs.remove(_key(kind, 'last_error_at'));
  }

  Future<void> recordFailure(BackupKind kind, DateTime at, String message) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(kind, 'last_error'), message);
    await prefs.setString(_key(kind, 'last_error_at'), at.toIso8601String());
  }
}
