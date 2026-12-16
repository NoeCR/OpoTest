import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'database/app_database.dart';
import 'features/backup/application/content_backup_service.dart';
import 'features/backup/application/progress_backup_service.dart';
import 'features/backup/data/content_backup_repository_impl.dart';
import 'features/backup/data/progress_backup_repository_impl.dart';
import 'features/custom_tests/application/custom_test_service.dart';
import 'features/custom_tests/data/custom_test_repository_impl.dart';
import 'features/daily_focus/application/daily_focus_service.dart';
import 'features/daily_streak/application/daily_streak_service.dart';
import 'features/failed_questions_export/application/failed_questions_collector.dart';
import 'features/failed_questions_export/application/failed_questions_export_service.dart';
import 'features/in_progress_session/data/in_progress_session_store.dart';
import 'features/profile_sync/application/profile_sync_service.dart';
import 'features/profile_sync/data/profile_sync_repository_factory.dart';
import 'features/profile_sync/data/profile_sync_settings.dart';
import 'features/random_tests/application/random_test_service.dart';
import 'features/scheduled_backup/application/scheduled_backup_service.dart';
import 'features/temario_search/application/temario_search_service.dart';
import 'features/weak_points/application/weak_points_service.dart';
import 'services/test_preferences.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = AppDatabase();
  await AppDatabase.init();
  final testPrefs = TestPreferences();
  await testPrefs.load();
  final state = AppState(db);
  await state.bootstrap();
  final customTestService = CustomTestService(CustomTestRepositoryImpl(db));
  final inProgressSessionStore = InProgressSessionStore(db);
  final contentBackupService = ContentBackupService(ContentBackupRepositoryImpl(db));
  final progressBackupService = ProgressBackupService(ProgressBackupRepositoryImpl(db));
  final randomTestService = RandomTestService(db);
  final failedQuestionsCollector = FailedQuestionsCollector(db);
  final failedQuestionsExportService = FailedQuestionsExportService(
    failedQuestionsCollector,
  );
  final profileSyncSettings = ProfileSyncSettings();
  final profileSyncFactory = ProfileSyncRepositoryFactory(profileSyncSettings);
  final profileSyncService = ProfileSyncService(
    db: db,
    progressRepository: ProgressBackupRepositoryImpl(db),
    openRepository: profileSyncFactory.open,
    settings: profileSyncSettings,
  );
  final dailyFocusService = DailyFocusService(db, failedQuestionsCollector);
  final dailyStreakService = DailyStreakService(db);
  final temarioSearchService = TemarioSearchService(db);
  final weakPointsService = WeakPointsService(db);
  final scheduledBackupService = ScheduledBackupService(
    contentRepository: ContentBackupRepositoryImpl(db),
    progressRepository: ProgressBackupRepositoryImpl(db),
  );
  await scheduledBackupService.load();
  runApp(
    MultiProvider(
      providers: [
        Provider<AppDatabase>.value(value: db),
        Provider<CustomTestService>.value(value: customTestService),
        Provider<InProgressSessionStore>.value(value: inProgressSessionStore),
        Provider<ContentBackupService>.value(value: contentBackupService),
        Provider<ProgressBackupService>.value(value: progressBackupService),
        Provider<RandomTestService>.value(value: randomTestService),
        Provider<FailedQuestionsExportService>.value(value: failedQuestionsExportService),
        Provider<ProfileSyncService>.value(value: profileSyncService),
        Provider<DailyFocusService>.value(value: dailyFocusService),
        Provider<DailyStreakService>.value(value: dailyStreakService),
        Provider<TemarioSearchService>.value(value: temarioSearchService),
        Provider<WeakPointsService>.value(value: weakPointsService),
        ChangeNotifierProvider<TestPreferences>.value(value: testPrefs),
        ChangeNotifierProvider<AppState>.value(value: state),
        ChangeNotifierProvider<ScheduledBackupService>.value(value: scheduledBackupService),
      ],
      child: const OpoTestApp(),
    ),
  );
  unawaited(_runStartupBackups(scheduledBackupService));
}

Future<void> _runStartupBackups(ScheduledBackupService service) async {
  // Deja pintar la primera pantalla antes de leer toda la base.
  await Future<void>.delayed(const Duration(seconds: 3));
  final results = await service.runDue();
  if (results.isEmpty) return;
  final failed = results.where((r) => !r.ok).toList();
  final message = failed.isEmpty
      ? 'Copia automática guardada: ${results.map((r) => r.kind.label.toLowerCase()).join(' y ')}.'
      : 'La copia automática falló (${failed.map((r) => r.kind.label.toLowerCase()).join(' y ')}). '
          'Revisa Configuración › Copias automáticas.';
  appMessengerKey.currentState?.showSnackBar(SnackBar(content: Text(message)));
}
