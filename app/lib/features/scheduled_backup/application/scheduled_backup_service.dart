import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../backup/domain/backup_repository.dart';
import '../data/scheduled_backup_store.dart';
import '../domain/scheduled_backup_config.dart';

class ScheduledBackupException implements Exception {
  ScheduledBackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ScheduledBackupResult {
  const ScheduledBackupResult({required this.kind, this.filePath, this.error});

  final BackupKind kind;
  final String? filePath;
  final String? error;

  bool get ok => error == null;
}

/// Copias automáticas de progreso y temario en una carpeta elegida por el usuario.
/// Se lanzan al abrir la app cuando vence el periodo de cada tipo.
class ScheduledBackupService extends ChangeNotifier {
  ScheduledBackupService({
    required ContentBackupRepository contentRepository,
    required ProgressBackupRepository progressRepository,
    ScheduledBackupStore? store,
    DateTime Function()? clock,
  })  : _content = contentRepository,
        _progress = progressRepository,
        _store = store ?? ScheduledBackupStore(),
        _clock = clock ?? DateTime.now;

  final ContentBackupRepository _content;
  final ProgressBackupRepository _progress;
  final ScheduledBackupStore _store;
  final DateTime Function() _clock;

  String? directory;
  final Map<BackupKind, BackupKindConfig> configs = Map.of(defaultBackupConfigs);
  final Map<BackupKind, BackupRunStatus> statuses = {
    for (final kind in BackupKind.values) kind: const BackupRunStatus(),
  };
  bool running = false;

  Future<void> load() async {
    directory = await _store.directory();
    for (final kind in BackupKind.values) {
      configs[kind] = await _store.config(kind);
      statuses[kind] = await _store.status(kind);
    }
    notifyListeners();
  }

  /// Guarda la carpeta solo si existe y se puede escribir en ella.
  Future<void> setDirectory(String path) async {
    await _ensureWritable(path);
    directory = path;
    await _store.setDirectory(path);
    notifyListeners();
  }

  Future<void> clearDirectory() async {
    directory = null;
    await _store.setDirectory(null);
    notifyListeners();
  }

  Future<void> setConfig(BackupKind kind, BackupKindConfig config) async {
    configs[kind] = config;
    await _store.setConfig(kind, config);
    notifyListeners();
  }

  bool isDue(BackupKind kind) =>
      directory != null && isBackupDue(configs[kind]!.period, statuses[kind]!.lastRunAt, _clock());

  /// Hace las copias que han vencido. Sin carpeta configurada no hace nada.
  Future<List<ScheduledBackupResult>> runDue() async {
    if (directory == null || running) return const [];
    final due = [for (final kind in BackupKind.values) if (isDue(kind)) kind];
    if (due.isEmpty) return const [];
    return _runKinds(due);
  }

  Future<ScheduledBackupResult> runNow(BackupKind kind) async {
    if (directory == null) {
      return ScheduledBackupResult(kind: kind, error: 'Elige primero una carpeta para las copias.');
    }
    if (running) {
      return ScheduledBackupResult(kind: kind, error: 'Ya hay una copia en curso.');
    }
    return (await _runKinds([kind])).single;
  }

  Future<List<ScheduledBackupResult>> _runKinds(List<BackupKind> kinds) async {
    running = true;
    notifyListeners();
    final results = <ScheduledBackupResult>[];
    try {
      for (final kind in kinds) {
        results.add(await _runOne(kind, directory!));
      }
    } finally {
      running = false;
      notifyListeners();
    }
    return results;
  }

  Future<ScheduledBackupResult> _runOne(BackupKind kind, String dirPath) async {
    final at = _clock();
    try {
      final dir = Directory(dirPath);
      if (!dir.existsSync()) {
        throw ScheduledBackupException('La carpeta ya no existe: $dirPath');
      }
      final payload = switch (kind) {
        BackupKind.progress => await _progress.buildExportPayload(),
        BackupKind.content => await _content.buildExportPayload(),
      };
      final filePath = p.join(dirPath, autoBackupFileName(kind, at));
      await _writeJson(filePath, payload);
      await _prune(dir, kind, configs[kind]!.keep);
      await _store.recordSuccess(kind, at, filePath);
      statuses[kind] = await _store.status(kind);
      return ScheduledBackupResult(kind: kind, filePath: filePath);
    } catch (e) {
      final message = _describe(e, dirPath);
      await _store.recordFailure(kind, at, message);
      statuses[kind] = await _store.status(kind);
      return ScheduledBackupResult(kind: kind, error: message);
    }
  }

  /// El temario ocupa varios MB: se codifica fuera del hilo de la interfaz.
  /// Se escribe a `.tmp` y se renombra para que una copia a medias nunca cuente como válida.
  static Future<void> _writeJson(String filePath, Map<String, dynamic> payload) {
    return Isolate.run(() async {
      final tmp = File('$filePath.tmp');
      await tmp.writeAsString(jsonEncode(payload), flush: true);
      await tmp.rename(filePath);
    });
  }

  static Future<void> _prune(Directory dir, BackupKind kind, int keep) async {
    final prefix = autoBackupPrefix(kind);
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) {
          final name = p.basename(f.path);
          return name.startsWith(prefix) && name.endsWith('.json');
        })
        .toList()
      ..sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));
    for (final old in files.skip(keep)) {
      try {
        await old.delete();
      } on FileSystemException {
        // Copias de otra instalación: Android no deja borrarlas; se ignoran.
      }
    }
  }

  static Future<void> _ensureWritable(String path) async {
    final dir = Directory(path);
    if (!dir.existsSync()) {
      throw ScheduledBackupException('La carpeta no existe: $path');
    }
    final probe = File(p.join(path, '.opotest-write-test'));
    try {
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
    } on FileSystemException {
      throw ScheduledBackupException(
        'OpoTest no puede escribir en esa carpeta. En Android elige una dentro de Documentos o Descargas.',
      );
    }
  }

  static String _describe(Object error, String dirPath) {
    if (error is ScheduledBackupException) return error.message;
    if (error is FileSystemException) {
      final reason = error.osError?.message ?? error.message;
      return 'No se pudo escribir en $dirPath: $reason';
    }
    return error.toString();
  }
}
