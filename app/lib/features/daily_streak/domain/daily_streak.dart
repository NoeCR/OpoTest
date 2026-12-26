/// Día de calendario local (sin hora) a partir de un instante.
DateTime calendarDay(DateTime value) {
  final local = value.toLocal();
  return DateTime(local.year, local.month, local.day);
}

class DailyAttemptPoint {
  const DailyAttemptPoint({
    required this.finishedAt,
    required this.answeredCount,
  });

  final DateTime finishedAt;
  final int answeredCount;
}

class DailyStreakSnapshot {
  const DailyStreakSnapshot({
    required this.streakDays,
    required this.questionsToday,
    required this.testsToday,
    required this.dailyGoal,
    this.doubleOrNothingActive = false,
    this.effectiveDailyGoal,
  });

  final int streakDays;
  final int questionsToday;
  final int testsToday;
  final int dailyGoal;
  final bool doubleOrNothingActive;
  final int? effectiveDailyGoal;

  int get targetGoal => effectiveDailyGoal ?? dailyGoal;

  bool get goalMet => targetGoal > 0 && questionsToday >= targetGoal;

  double get progress {
    final target = targetGoal;
    if (target <= 0) return 0;
    final ratio = questionsToday / target;
    if (ratio < 0) return 0;
    if (ratio > 1) return 1;
    return ratio;
  }

  String get streakLabel {
    if (streakDays <= 0) return 'Sin racha';
    if (streakDays == 1) return '1 día seguido';
    return '$streakDays días seguidos';
  }

  String get cupoLabel => '$questionsToday / $targetGoal preguntas hoy';

  String? get doubleOrNothingBanner {
    if (!doubleOrNothingActive || goalMet) return null;
    return 'Doble o nada: responde el doble del cupo para mantener tu racha.';
  }
}

Map<DateTime, int> questionsByCalendarDay(List<DailyAttemptPoint> attempts) {
  final byDay = <DateTime, int>{};
  for (final attempt in attempts) {
    final day = calendarDay(attempt.finishedAt);
    final count = attempt.answeredCount < 0 ? 0 : attempt.answeredCount;
    byDay[day] = (byDay[day] ?? 0) + count;
  }
  return byDay;
}

bool dayMetDailyGoal(Map<DateTime, int> byDay, DateTime day, int dailyGoal) {
  return (byDay[day] ?? 0) >= dailyGoal;
}

/// Días consecutivos con cupo cumplido hacia atrás desde [endDay] (incluido).
int consecutiveGoalDaysEnding(
  Map<DateTime, int> byDay,
  DateTime endDay,
  int dailyGoal,
) {
  var cursor = endDay;
  var count = 0;
  while (dayMetDailyGoal(byDay, cursor, dailyGoal)) {
    count++;
    cursor = cursor.subtract(const Duration(days: 1));
  }
  return count;
}

/// Ventana de recuperación: fallo en D−2, 0 preguntas en D−1, hoy D es doble cupo.
DoubleOrNothingRecovery? recoveryForToday({
  required Map<DateTime, int> byDay,
  required DateTime today,
  required int dailyGoal,
  required bool enabled,
}) {
  if (!enabled || dailyGoal < 1) return null;
  final yesterday = today.subtract(const Duration(days: 1));
  final failureDay = today.subtract(const Duration(days: 2));
  if ((byDay[yesterday] ?? 0) != 0) return null;
  if ((byDay[failureDay] ?? 0) >= dailyGoal) return null;
  final lastGoodDay = failureDay.subtract(const Duration(days: 1));
  final preserved = consecutiveGoalDaysEnding(byDay, lastGoodDay, dailyGoal);
  if (preserved <= 0) return null;
  return DoubleOrNothingRecovery(
    preservedStreakDays: preserved,
    recoveryGoal: dailyGoal * 2,
  );
}

class DoubleOrNothingRecovery {
  const DoubleOrNothingRecovery({
    required this.preservedStreakDays,
    required this.recoveryGoal,
  });

  final int preservedStreakDays;
  final int recoveryGoal;
}

DailyStreakSnapshot buildDailyStreak({
  required List<DailyAttemptPoint> attempts,
  required int dailyGoal,
  required DateTime now,
  bool doubleOrNothingEnabled = true,
}) {
  final goal = dailyGoal < 1 ? 40 : dailyGoal;
  final today = calendarDay(now);
  final byDay = questionsByCalendarDay(attempts);

  var questionsToday = byDay[today] ?? 0;
  var testsToday = 0;
  for (final attempt in attempts) {
    if (calendarDay(attempt.finishedAt) == today) testsToday++;
  }

  final recovery = recoveryForToday(
    byDay: byDay,
    today: today,
    dailyGoal: goal,
    enabled: doubleOrNothingEnabled,
  );

  if (recovery != null) {
    final met = questionsToday >= recovery.recoveryGoal;
    final streakDays =
        met ? recovery.preservedStreakDays + 1 : recovery.preservedStreakDays;
    return DailyStreakSnapshot(
      streakDays: streakDays,
      questionsToday: questionsToday,
      testsToday: testsToday,
      dailyGoal: goal,
      doubleOrNothingActive: true,
      effectiveDailyGoal: recovery.recoveryGoal,
    );
  }

  final yesterday = today.subtract(const Duration(days: 1));
  final recoveryFailedYesterday = doubleOrNothingEnabled &&
      _wasMissedRecoveryDay(byDay: byDay, day: yesterday, dailyGoal: goal);

  if (recoveryFailedYesterday) {
    return DailyStreakSnapshot(
      streakDays: dayMetDailyGoal(byDay, today, goal) ? 1 : 0,
      questionsToday: questionsToday,
      testsToday: testsToday,
      dailyGoal: goal,
    );
  }

  final streakDays = _normalGoalStreakDays(byDay: byDay, today: today, dailyGoal: goal);

  return DailyStreakSnapshot(
    streakDays: streakDays,
    questionsToday: questionsToday,
    testsToday: testsToday,
    dailyGoal: goal,
  );
}

bool _wasMissedRecoveryDay({
  required Map<DateTime, int> byDay,
  required DateTime day,
  required int dailyGoal,
}) {
  final failureDay = day.subtract(const Duration(days: 2));
  final dayBeforeFailure = failureDay.subtract(const Duration(days: 1));
  if ((byDay[day.subtract(const Duration(days: 1))] ?? 0) != 0) return false;
  if ((byDay[failureDay] ?? 0) >= dailyGoal) return false;
  if (consecutiveGoalDaysEnding(byDay, dayBeforeFailure, dailyGoal) <= 0) {
    return false;
  }
  return (byDay[day] ?? 0) < dailyGoal * 2;
}

int _normalGoalStreakDays({
  required Map<DateTime, int> byDay,
  required DateTime today,
  required int dailyGoal,
}) {
  final yesterday = today.subtract(const Duration(days: 1));
  final DateTime anchor;
  if (dayMetDailyGoal(byDay, today, dailyGoal)) {
    anchor = today;
  } else if (dayMetDailyGoal(byDay, yesterday, dailyGoal)) {
    anchor = yesterday;
  } else if ((byDay[today] ?? 0) > 0) {
    return 0;
  } else {
    return 0;
  }
  return consecutiveGoalDaysEnding(byDay, anchor, dailyGoal);
}