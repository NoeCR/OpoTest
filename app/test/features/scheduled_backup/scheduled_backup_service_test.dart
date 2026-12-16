import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:opotest/features/backup/domain/backup_repository.dart';
import 'package:opotest/features/scheduled_backup/application/scheduled_backup_service.dart';
import 'package:opotest/features/scheduled_backup/domain/scheduled_backup_config.dart';

class _FakeContentRepository implements ContentBackupRepository {
  @override
  Future<Map<String, dynamic>> buildExportPayload() async => {'kind': 'content_backup', 'tests': []};

  @override
  Future<ContentImportResult> importPayload(Map<String, dynamic> payload) => throw UnimplementedError();
}

class _FakeProgressRepository implements ProgressBackupRepository {
  @override
  Future<Map<String, dynamic>> buildExportPayload({String? userId}) async =>
      {'kind': 'progress_backup', 'users': []};

  @override
  Future<ProgressImportResult> importPayload(
    Map<String, dynamic> payload, {
    bool replaceExistingUsers = false,
  }) =>
      throw UnimplementedError();
}

void main() {
  group('isBackupDue', () {
    final now = DateTime(2026, 12, 16, 9);

    test('desactivada nunca toca; sin copia previa siempre toca', () {
      expect(isBackupDue(BackupPeriod.off, null, now), isFalse);
      expect(isBackupDue(BackupPeriod.daily, null, now), isTrue);
    });

    test('diaria cuenta días naturales, no 24 horas', () {
      expect(isBackupDue(BackupPeriod.daily, DateTime(2026, 12, 16, 8), now), isFalse);
      expect(isBackupDue(BackupPeriod.daily, DateTime(2026, 12, 15, 22), now), isTrue);
    });

    test('semanal y mensual', () {
      expect(isBackupDue(BackupPeriod.weekly, DateTime(2026, 12, 10), now), isFalse);
      expect(isBackupDue(BackupPeriod.weekly, DateTime(2026, 12, 9), now), isTrue);
      expect(isBackupDue(BackupPeriod.monthly, DateTime(2026, 11, 17), now), isFalse);
      expect(isBackupDue(BackupPeriod.monthly, DateTime(2026, 11, 16), now), isTrue);
    });

    test('una semana que cruza el cambio de hora sigue contando 7 días', () {
      expect(
        isBackupDue(BackupPeriod.weekly, DateTime(2026, 3, 23, 9), DateTime(2026, 3, 30, 9)),
        isTrue,
      );
    });
  });

  group('ScheduledBackupService', () {
    late Directory tempDir;
    late DateTime now;

    ScheduledBackupService build() => ScheduledBackupService(
          contentRepository: _FakeContentRepository(),
          progressRepository: _FakeProgressRepository(),
          clock: () => now,
        );

    List<String> backupFiles() => tempDir
        .listSync()
        .whereType<File>()
        .map((f) => p.basename(f.path))
        .where((name) => name.startsWith('OpoTest-auto-'))
        .toList()
      ..sort();

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      tempDir = await Directory.systemTemp.createTemp('opotest_scheduled_backup_');
      now = DateTime(2026, 12, 16, 9);
    });

    tearDown(() async {
      if (tempDir.existsSync()) await tempDir.delete(recursive: true);
    });

    test('sin carpeta no hace copias', () async {
      final service = build();
      await service.load();
      expect(await service.runDue(), isEmpty);
    });

    test('primera apertura copia progreso y temario; el mismo día no repite', () async {
      final service = build();
      await service.load();
      await service.setDirectory(tempDir.path);

      final results = await service.runDue();
      expect(results.map((r) => r.ok), [true, true]);
      expect(backupFiles(), [
        'OpoTest-auto-progreso-2026-12-16_09-00-00.json',
        'OpoTest-auto-temario-2026-12-16_09-00-00.json',
      ]);
      final progress = jsonDecode(File(results.first.filePath!).readAsStringSync()) as Map;
      expect(progress['kind'], 'progress_backup');
      expect(service.statuses[BackupKind.progress]!.lastRunAt, now);

      now = DateTime(2026, 12, 16, 20);
      expect(await service.runDue(), isEmpty);
    });

    test('cada tipo sigue su periodo', () async {
      final service = build();
      await service.load();
      await service.setDirectory(tempDir.path);
      await service.runDue();

      now = DateTime(2026, 12, 17, 9);
      final results = await service.runDue();
      expect(results.map((r) => r.kind), [BackupKind.progress]);
    });

    test('conserva solo las últimas N copias de cada tipo', () async {
      final service = build();
      await service.load();
      await service.setDirectory(tempDir.path);
      await service.setConfig(
        BackupKind.progress,
        const BackupKindConfig(period: BackupPeriod.daily, keep: 2),
      );
      await service.setConfig(
        BackupKind.content,
        const BackupKindConfig(period: BackupPeriod.off, keep: 3),
      );

      for (final day in [16, 17, 18, 19]) {
        now = DateTime(2026, 12, day, 9);
        await service.runDue();
      }

      expect(backupFiles(), [
        'OpoTest-auto-progreso-2026-12-18_09-00-00.json',
        'OpoTest-auto-progreso-2026-12-19_09-00-00.json',
      ]);
    });

    test('si la carpeta desaparece registra el error y lo reintenta en la siguiente apertura', () async {
      final service = build();
      await service.load();
      await service.setDirectory(tempDir.path);
      await tempDir.delete(recursive: true);

      final results = await service.runDue();
      expect(results.every((r) => !r.ok), isTrue);
      expect(results.first.error, contains('ya no existe'));
      final status = service.statuses[BackupKind.progress]!;
      expect(status.lastError, isNotNull);
      expect(status.lastRunAt, isNull);
      expect(service.isDue(BackupKind.progress), isTrue);
    });

    test('rechaza una carpeta que no existe', () async {
      final service = build();
      await service.load();
      expect(
        () => service.setDirectory(p.join(tempDir.path, 'no-existe')),
        throwsA(isA<ScheduledBackupException>()),
      );
      expect(service.directory, isNull);
    });

    test('la configuración y la última copia sobreviven a reiniciar la app', () async {
      final first = build();
      await first.load();
      await first.setDirectory(tempDir.path);
      await first.setConfig(
        BackupKind.content,
        const BackupKindConfig(period: BackupPeriod.monthly, keep: 10),
      );
      await first.runDue();

      final second = build();
      await second.load();
      expect(second.directory, tempDir.path);
      expect(second.configs[BackupKind.content]!.period, BackupPeriod.monthly);
      expect(second.configs[BackupKind.content]!.keep, 10);
      expect(second.statuses[BackupKind.progress]!.lastRunAt, now);
      expect(await second.runDue(), isEmpty);
    });
  });
}
