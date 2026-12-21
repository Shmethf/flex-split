import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../models/workout_models.dart';
import '../state/tracker_controller.dart';
import '../theme/app_theme.dart';

class ExerciseProgressPoint {
  const ExerciseProgressPoint({
    required this.week,
    required this.date,
    required this.profile,
    this.topLoadKg,
    required this.totalReps,
    required this.loadText,
    required this.repsText,
    this.rpe,
  });

  final int week;
  final String date;
  final String profile;
  final double? topLoadKg;
  final int totalReps;
  final String loadText;
  final String repsText;
  final String? rpe;
}

Map<String, List<ExerciseProgressPoint>> extractExerciseSeries(WorkoutLog log) {
  final sessions = log.sessions.values.toList()
    ..sort((a, b) {
      final weekCmp = a.week.compareTo(b.week);
      return weekCmp != 0 ? weekCmp : a.date.compareTo(b.date);
    });

  final map = <String, List<ExerciseProgressPoint>>{};
  for (final session in sessions) {
    for (final ex in session.exercises) {
      final name = ex.exerciseName.trim();
      if (name.isEmpty) {
        continue;
      }
      double? topLoad;
      var totalReps = 0;
      for (final s in ex.sets) {
        if (s.loadKg != null) {
          topLoad = topLoad == null ? s.loadKg : math.max(topLoad, s.loadKg!);
        }
        if (s.reps != null) {
          totalReps += s.reps!;
        }
      }
      final profileKey =
          (ex.profileOverride != null && ex.profileOverride!.trim().isNotEmpty)
          ? ex.profileOverride!
          : session.profile;

      map
          .putIfAbsent(name, () => [])
          .add(
            ExerciseProgressPoint(
              week: session.week,
              date: session.date,
              profile: profileKey,
              topLoadKg: topLoad,
              totalReps: totalReps,
              loadText: ex.loadText,
              repsText: ex.repsText,
              rpe: ex.rpe,
            ),
          );
    }
  }
  return map;
}

enum _ChartMetric { topLoadKg, totalReps }

class ProgressChartsScreen extends StatefulWidget {
  const ProgressChartsScreen({super.key, required this.controller});

  final TrackerController controller;

  @override
  State<ProgressChartsScreen> createState() => _ProgressChartsScreenState();
}

class _ProgressChartsScreenState extends State<ProgressChartsScreen> {
  String? _selectedExercise;
  _ChartMetric _metric = _ChartMetric.topLoadKg;

  Color _colorForProfile(ProgramData? program, String key) {
    if (program != null) {
      for (var i = 0; i < program.availableProfiles.length; i++) {
        if (program.availableProfiles[i].key == key) {
          return AppTheme.profileColorForIndex(i);
        }
      }
    }
    return AppTheme.profileColorForIndex(key.hashCode);
  }

  String _labelForProfile(ProgramData? program, String key) {
    if (program != null) {
      for (final p in program.availableProfiles) {
        if (p.key == key) {
          return p.label;
        }
      }
    }
    return key;
  }

  @override
  Widget build(BuildContext context) {
    final log = widget.controller.workoutLog;
    final program = widget.controller.program;

    if (log.sessions.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.show_chart, size: 40),
                  const SizedBox(height: 12),
                  Text(
                    'No workouts logged yet',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Log a session from the Schedule tab to unlock progression charts.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final seriesMap = extractExerciseSeries(log);
    final exerciseNames = seriesMap.keys.toList()..sort();
    final defaultWeighted = exerciseNames.firstWhere(
      (name) => (seriesMap[name] ?? const []).any((p) => p.topLoadKg != null),
      orElse: () => exerciseNames.isNotEmpty ? exerciseNames.first : '',
    );
    final activeExercise =
        (_selectedExercise != null && seriesMap.containsKey(_selectedExercise))
        ? _selectedExercise!
        : defaultWeighted;
    final points = seriesMap[activeExercise] ?? const [];
    final hasNumericLoad = points.any((p) => p.topLoadKg != null);
    final effectiveMetric =
        (_metric == _ChartMetric.topLoadKg && !hasNumericLoad)
        ? _ChartMetric.totalReps
        : _metric;

    final profileCounts = <String, int>{};
    for (final s in log.sessions.values) {
      profileCounts[s.profile] = (profileCounts[s.profile] ?? 0) + 1;
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Training Overview',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  '${log.sessions.length} sessions logged  |  ${exerciseNames.length} exercises tracked',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in profileCounts.entries)
                      _CountChip(
                        label:
                            '${_labelForProfile(program, entry.key)}: ${entry.value}',
                        color: _colorForProfile(program, entry.key),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (exerciseNames.isNotEmpty) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: activeExercise,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Exercise',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      for (final name in exerciseNames)
                        DropdownMenuItem<String>(
                          value: name,
                          child: Text(name, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _selectedExercise = value);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Top Load (kg)'),
                        selected: effectiveMetric == _ChartMetric.topLoadKg,
                        onSelected: (selected) {
                          if (selected && hasNumericLoad) {
                            setState(() => _metric = _ChartMetric.topLoadKg);
                          }
                        },
                      ),
                      ChoiceChip(
                        label: const Text('Total Reps'),
                        selected: effectiveMetric == _ChartMetric.totalReps,
                        onSelected: (selected) {
                          if (selected) {
                            setState(() => _metric = _ChartMetric.totalReps);
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 220,
                    child: _ExerciseLineChart(
                      points: points,
                      metric: effectiveMetric,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'History: $activeExercise',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  for (final point in points.reversed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: _colorForProfile(program, point.profile),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'W${point.week}  (${point.date})',
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                                Text(
                                  _labelForProfile(program, point.profile),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              '${point.repsText} @ ${point.loadText}${point.rpe != null ? ' (RPE ${point.rpe})' : ''}',
                              textAlign: TextAlign.end,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ExerciseLineChart extends StatelessWidget {
  const _ExerciseLineChart({required this.points, required this.metric});

  final List<ExerciseProgressPoint> points;
  final _ChartMetric metric;

  @override
  Widget build(BuildContext context) {
    final spots = <FlSpot>[];
    final validPoints = <ExerciseProgressPoint>[];

    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final value = metric == _ChartMetric.topLoadKg
          ? p.topLoadKg
          : p.totalReps.toDouble();
      if (value != null) {
        spots.add(FlSpot(i.toDouble(), value));
        validPoints.add(p);
      }
    }

    if (spots.isEmpty) {
      return Center(
        child: Text(
          metric == _ChartMetric.topLoadKg
              ? 'No numeric load logged yet. Switch to Total Reps for bodyweight movements.'
              : 'No rep entries logged yet.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }

    final yValues = spots.map((s) => s.y).toList();
    final minYVal = yValues.reduce(math.min);
    final maxYVal = yValues.reduce(math.max);
    final yPad = (maxYVal - minYVal).abs() < 0.001
        ? math.max(1.0, maxYVal * 0.2)
        : (maxYVal - minYVal) * 0.2;

    final minX = spots.length == 1 ? -0.5 : spots.first.x;
    final maxX = spots.length == 1 ? 0.5 : spots.last.x;
    const accent = Color(0xFF38BDF8);

    return LineChart(
      LineChartData(
        minX: minX,
        maxX: maxX,
        minY: math.max(0.0, minYVal - yPad),
        maxY: maxYVal + yPad,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => const FlLine(
            color: Color(0xFF334155),
            strokeWidth: 1,
            dashArray: [4, 4],
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 42,
              getTitlesWidget: (value, meta) {
                return Text(
                  value.toStringAsFixed(value % 1 == 0 ? 0 : 1),
                  style: Theme.of(context).textTheme.labelSmall,
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              getTitlesWidget: (value, meta) {
                final idx = value.round();
                if ((value - idx).abs() > 0.01 ||
                    idx < 0 ||
                    idx >= validPoints.length) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'W${validPoints[idx].week}',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                final idx = spot.spotIndex;
                final pt = validPoints[idx];
                return LineTooltipItem(
                  'W${pt.week} (${pt.date})\n${pt.repsText} @ ${pt.loadText}',
                  const TextStyle(color: Colors.white, fontSize: 12),
                );
              }).toList();
            },
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: spots.length > 2,
            color: accent,
            barWidth: 3,
            dotData: const FlDotData(show: true),
            belowBarData: BarAreaData(
              show: true,
              color: accent.withValues(alpha: 0.14),
            ),
          ),
        ],
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(label, style: Theme.of(context).textTheme.labelSmall),
    );
  }
}
