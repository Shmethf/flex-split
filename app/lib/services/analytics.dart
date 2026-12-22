import 'dart:math' as math;

import '../models/workout_models.dart';

class ExerciseProgressPoint {
  const ExerciseProgressPoint({
    required this.week,
    required this.date,
    required this.profile,
    this.topLoadKg,
    this.estimated1RmKg,
    this.totalVolumeKg,
    required this.totalReps,
    required this.loadText,
    required this.repsText,
    this.rpe,
    this.isPr = false,
  });

  final int week;
  final String date;
  final String profile;
  final double? topLoadKg;
  final double? estimated1RmKg;
  final double? totalVolumeKg;
  final int totalReps;
  final String loadText;
  final String repsText;
  final String? rpe;
  final bool isPr;
}

class TrainingOverviewStats {
  const TrainingOverviewStats({
    required this.sessionsLogged,
    required this.totalPlannedSessions,
    required this.completionPercent,
    required this.activeWeeksStreak,
    required this.profileCounts,
    required this.profilePercentages,
  });

  final int sessionsLogged;
  final int totalPlannedSessions;
  final int completionPercent;
  final int activeWeeksStreak;
  final Map<String, int> profileCounts;
  final Map<String, int> profilePercentages;
}

double? estimateEpley1Rm(double? loadKg, int? reps) {
  if (loadKg == null || loadKg <= 0 || reps == null || reps <= 0) {
    return null;
  }
  if (reps == 1) {
    return loadKg;
  }
  return loadKg * (1.0 + reps / 30.0);
}

double? estimateRepMaxFrom1Rm(double? e1rmKg, int targetReps) {
  if (e1rmKg == null || e1rmKg <= 0 || targetReps <= 0) {
    return null;
  }
  if (targetReps == 1) {
    return e1rmKg;
  }
  return e1rmKg / (1.0 + targetReps / 30.0);
}

({double? topLoad, double? e1Rm, double? volume, int totalReps})
_computeExerciseMetrics(ExerciseLog ex) {
  double? topLoad;
  double? bestE1Rm;
  double volumeSum = 0.0;
  var hasVolume = false;
  var totalReps = 0;

  for (final s in ex.sets) {
    if (s.loadKg != null) {
      topLoad = topLoad == null ? s.loadKg : math.max(topLoad, s.loadKg!);
    }
    if (s.reps != null) {
      totalReps += s.reps!;
    }
    final e1rm = estimateEpley1Rm(s.loadKg, s.reps);
    if (e1rm != null) {
      bestE1Rm = bestE1Rm == null ? e1rm : math.max(bestE1Rm, e1rm);
    }
    if (s.loadKg != null && s.reps != null && s.loadKg! > 0 && s.reps! > 0) {
      volumeSum += s.loadKg! * s.reps!;
      hasVolume = true;
    }
  }

  return (
    topLoad: topLoad,
    e1Rm: bestE1Rm,
    volume: hasVolume ? volumeSum : null,
    totalReps: totalReps,
  );
}

double? _scoreForMetrics({
  double? e1Rm,
  double? topLoad,
  required int totalReps,
}) {
  if (e1Rm != null && e1Rm > 0) {
    return e1Rm;
  }
  if (topLoad != null && topLoad > 0) {
    return topLoad;
  }
  if (totalReps > 0) {
    return totalReps.toDouble();
  }
  return null;
}

Map<String, List<ExerciseProgressPoint>> extractExerciseSeries(WorkoutLog log) {
  final sessions = log.sessions.values.toList()
    ..sort((a, b) {
      final weekCmp = a.week.compareTo(b.week);
      return weekCmp != 0 ? weekCmp : a.date.compareTo(b.date);
    });

  final map = <String, List<ExerciseProgressPoint>>{};
  final bestScores = <String, double>{};

  for (final session in sessions) {
    for (final ex in session.exercises) {
      final name = ex.exerciseName.trim();
      if (name.isEmpty) {
        continue;
      }
      final metrics = _computeExerciseMetrics(ex);
      final profileKey =
          (ex.profileOverride != null && ex.profileOverride!.trim().isNotEmpty)
          ? ex.profileOverride!
          : session.profile;

      final normalized = name.toLowerCase();
      final score = _scoreForMetrics(
        e1Rm: metrics.e1Rm,
        topLoad: metrics.topLoad,
        totalReps: metrics.totalReps,
      );
      var isPr = false;
      if (score != null) {
        final previousBest = bestScores[normalized];
        if (previousBest == null) {
          bestScores[normalized] = score;
        } else if (score > previousBest + 0.001) {
          isPr = true;
          bestScores[normalized] = score;
        }
      }

      map
          .putIfAbsent(name, () => [])
          .add(
            ExerciseProgressPoint(
              week: session.week,
              date: session.date,
              profile: profileKey,
              topLoadKg: metrics.topLoad,
              estimated1RmKg: metrics.e1Rm,
              totalVolumeKg: metrics.volume,
              totalReps: metrics.totalReps,
              loadText: ex.loadText,
              repsText: ex.repsText,
              rpe: ex.rpe,
              isPr: isPr,
            ),
          );
    }
  }
  return map;
}

List<String> detectNewPrExercises(
  WorkoutLog existingLog,
  SessionRecord incoming,
) {
  final priorBest = <String, double>{};
  for (final entry in existingLog.sessions.entries) {
    if (entry.key == incoming.sessionKey) {
      continue;
    }
    for (final ex in entry.value.exercises) {
      final name = ex.exerciseName.trim().toLowerCase();
      if (name.isEmpty) {
        continue;
      }
      final metrics = _computeExerciseMetrics(ex);
      final score = _scoreForMetrics(
        e1Rm: metrics.e1Rm,
        topLoad: metrics.topLoad,
        totalReps: metrics.totalReps,
      );
      if (score != null) {
        final current = priorBest[name];
        if (current == null || score > current) {
          priorBest[name] = score;
        }
      }
    }
  }

  final prNames = <String>[];
  final seen = <String>{};
  for (final ex in incoming.exercises) {
    final trimmed = ex.exerciseName.trim();
    if (trimmed.isEmpty) {
      continue;
    }
    final normalized = trimmed.toLowerCase();
    final baseline = priorBest[normalized];
    if (baseline == null || seen.contains(normalized)) {
      continue;
    }
    final metrics = _computeExerciseMetrics(ex);
    final score = _scoreForMetrics(
      e1Rm: metrics.e1Rm,
      topLoad: metrics.topLoad,
      totalReps: metrics.totalReps,
    );
    if (score != null && score > baseline + 0.001) {
      seen.add(normalized);
      prNames.add(trimmed);
    }
  }
  return prNames;
}

TrainingOverviewStats computeTrainingOverview(
  WorkoutLog log,
  ProgramData? program,
) {
  final sessionsLogged = log.sessions.length;
  final totalPlannedSessions =
      program?.weeks.fold<int>(0, (sum, w) => sum + w.days.length) ?? 0;
  final completionPercent = totalPlannedSessions > 0
      ? ((sessionsLogged / totalPlannedSessions) * 100).round().clamp(0, 100)
      : 0;

  final weeksSet = <int>{};
  final profileCounts = <String, int>{};
  for (final s in log.sessions.values) {
    weeksSet.add(s.week);
    profileCounts[s.profile] = (profileCounts[s.profile] ?? 0) + 1;
  }

  var activeWeeksStreak = 0;
  if (weeksSet.isNotEmpty) {
    final maxWeek = weeksSet.reduce(math.max);
    var cursor = maxWeek;
    while (weeksSet.contains(cursor)) {
      activeWeeksStreak++;
      cursor--;
    }
  }

  final profilePercentages = <String, int>{};
  if (sessionsLogged > 0) {
    profileCounts.forEach((key, count) {
      profilePercentages[key] = ((count / sessionsLogged) * 100).round();
    });
  }

  return TrainingOverviewStats(
    sessionsLogged: sessionsLogged,
    totalPlannedSessions: totalPlannedSessions,
    completionPercent: completionPercent,
    activeWeeksStreak: activeWeeksStreak,
    profileCounts: profileCounts,
    profilePercentages: profilePercentages,
  );
}
