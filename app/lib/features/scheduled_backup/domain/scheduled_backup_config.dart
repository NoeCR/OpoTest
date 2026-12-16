enum BackupKind {
  progress('progreso', 'Progreso'),
  content('temario', 'Temario');

  const BackupKind(this.fileTag, this.label);

  /// Parte del nombre de archivo: `OpoTest-auto-<fileTag>-<fecha>.json`.
  final String fileTag;
  final String label;
}

enum BackupPeriod {
  off(0, 'Desactivada'),
  daily(1, 'Cada día'),
  weekly(7, 'Cada semana'),
  monthly(30, 'Cada mes');

  const BackupPeriod(this.days, this.label);

  final int days;
  final String label;

  static BackupPeriod fromName(String? name, BackupPeriod fallback) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return fallback;
  }
}

const backupKeepOptions = [3, 5, 10, 20];

class BackupKindConfig {
  const BackupKindConfig({required this.period, required this.keep});

  final BackupPeriod period;

  /// Copias automáticas que se conservan; las más antiguas se borran.
  final int keep;

  BackupKindConfig copyWith({BackupPeriod? period, int? keep}) =>
      BackupKindConfig(period: period ?? this.period, keep: keep ?? this.keep);
}

const defaultBackupConfigs = {
  BackupKind.progress: BackupKindConfig(period: BackupPeriod.daily, keep: 5),
  BackupKind.content: BackupKindConfig(period: BackupPeriod.weekly, keep: 3),
};

class BackupRunStatus {
  const BackupRunStatus({this.lastRunAt, this.lastFilePath, this.lastError, this.lastErrorAt});

  final DateTime? lastRunAt;
  final String? lastFilePath;
  final String? lastError;
  final DateTime? lastErrorAt;
}

/// Toca copia si han pasado al menos `period.days` días naturales desde la última.
/// Por días y no por horas: una copia diaria a las 22:00 no debe saltarse al abrir a las 9:00.
bool isBackupDue(BackupPeriod period, DateTime? lastRunAt, DateTime now) {
  if (period == BackupPeriod.off) return false;
  if (lastRunAt == null) return true;
  // En UTC para que un cambio de hora (día de 23 h) no reste un día.
  final last = DateTime.utc(lastRunAt.year, lastRunAt.month, lastRunAt.day);
  final today = DateTime.utc(now.year, now.month, now.day);
  return today.difference(last).inDays >= period.days;
}

String autoBackupPrefix(BackupKind kind) => 'OpoTest-auto-${kind.fileTag}-';

String autoBackupFileName(BackupKind kind, DateTime at) {
  String two(int n) => n.toString().padLeft(2, '0');
  final stamp = '${at.year}-${two(at.month)}-${two(at.day)}_${two(at.hour)}-${two(at.minute)}-${two(at.second)}';
  return '${autoBackupPrefix(kind)}$stamp.json';
}
