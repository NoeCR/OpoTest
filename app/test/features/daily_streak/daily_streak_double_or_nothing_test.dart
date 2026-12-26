import 'package:flutter_test/flutter_test.dart';
import 'package:opotest/features/daily_streak/domain/daily_streak.dart';

void main() {
  DailyAttemptPoint point(DateTime at, int answered) =>
      DailyAttemptPoint(finishedAt: at, answeredCount: answered);

  group('doble o nada', () {
    final recoveryDay = DateTime(2026, 8, 31, 10);
    final skipDay = DateTime(2026, 8, 30);
    final failDay = DateTime(2026, 8, 29);
    final goodDays = [
      DateTime(2026, 8, 28),
      DateTime(2026, 8, 27),
      DateTime(2026, 8, 26),
    ];

    List<DailyAttemptPoint> baseHistory({
      int failAnswered = 10,
      int recoveryAnswered = 0,
    }) {
      return [
        for (final d in goodDays) point(d, 40),
        point(failDay, failAnswered),
        if (recoveryAnswered > 0) point(recoveryDay, recoveryAnswered),
      ];
    }

    test('día D fallo, D+1 sin entrenar, D+2 activa recuperación y doble cupo', () {
      final snap = buildDailyStreak(
        attempts: baseHistory(),
        dailyGoal: 40,
        now: recoveryDay,
      );

      expect(snap.doubleOrNothingActive, isTrue);
      expect(snap.targetGoal, 80);
      expect(snap.questionsToday, 0);
      expect(snap.streakDays, 3);
      expect(snap.goalMet, isFalse);
      expect(snap.cupoLabel, '0 / 80 preguntas hoy');
    });

    test('recuperación D+2 con doble cupo cumplido mantiene y amplía la racha', () {
      final snap = buildDailyStreak(
        attempts: baseHistory(recoveryAnswered: 80),
        dailyGoal: 40,
        now: recoveryDay,
      );

      expect(snap.doubleOrNothingActive, isTrue);
      expect(snap.goalMet, isTrue);
      expect(snap.streakDays, 4);
    });

    test('recuperación D+2 sin doble cupo pierde la racha al día siguiente', () {
      final afterRecovery = DateTime(2026, 9, 1, 9);
      final snap = buildDailyStreak(
        attempts: [
          ...baseHistory(recoveryAnswered: 50),
        ],
        dailyGoal: 40,
        now: afterRecovery,
      );

      expect(snap.streakDays, 0);
      expect(snap.doubleOrNothingActive, isFalse);
    });

    test('si D+1 entrena pero no llega al cupo no hay ventana doble o nada', () {
      final snap = buildDailyStreak(
        attempts: [
          for (final d in goodDays) point(d, 40),
          point(failDay, 12),
          point(skipDay, 15),
        ],
        dailyGoal: 40,
        now: recoveryDay,
      );

      expect(snap.doubleOrNothingActive, isFalse);
      expect(snap.streakDays, 0);
    });

    test('con la mecánica desactivada no aplica recuperación', () {
      final snap = buildDailyStreak(
        attempts: baseHistory(),
        dailyGoal: 40,
        now: recoveryDay,
        doubleOrNothingEnabled: false,
      );

      expect(snap.doubleOrNothingActive, isFalse);
      expect(snap.targetGoal, 40);
      expect(snap.streakDays, 0);
    });

    test('solo el cupo normal en día de recuperación no salva la racha', () {
      final afterRecovery = DateTime(2026, 9, 1, 9);
      final snap = buildDailyStreak(
        attempts: baseHistory(recoveryAnswered: 40),
        dailyGoal: 40,
        now: afterRecovery,
      );

      expect(snap.streakDays, 0);
    });
  });
}