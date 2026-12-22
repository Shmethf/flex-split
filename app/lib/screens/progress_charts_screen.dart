import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../models/workout_models.dart';
import '../services/analytics.dart';
import '../state/tracker_controller.dart';
import '../theme/app_theme.dart';

export '../services/analytics.dart';

enum _ChartMetric { topLoadKg, totalVolumeKg, totalReps }

String _fmtKg(double value) {
  return (value - value.roundToDouble()).abs() < 0.05
      ? value.round().toString()
      : value.toStringAsFixed(1);
}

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
        (!hasNumericLoad && _metric != _ChartMetric.totalReps)
        ? _ChartMetric.totalReps
        : _metric;

    final overview = computeTrainingOverview(log, program);

    double? bestLoad;
    double? bestE1Rm;
    double? bestVolume;
    var bestReps = 0;
    for (final p in points) {
      if (p.topLoadKg != null) {
        bestLoad = bestLoad == null
            ? p.topLoadKg
            : math.max(bestLoad, p.topLoadKg!);
      }
      if (p.estimated1RmKg != null) {
        bestE1Rm = bestE1Rm == null
            ? p.estimated1RmKg
            : math.max(bestE1Rm, p.estimated1RmKg!);
      }
      if (p.totalVolumeKg != null) {
        bestVolume = bestVolume == null
            ? p.totalVolumeKg
            : math.max(bestVolume, p.totalVolumeKg!);
      }
      if (p.totalReps > bestReps) {
        bestReps = p.totalReps;
      }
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Training Overview',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (overview.activeWeeksStreak > 0)
                      _CountChip(
                        label: '${overview.activeWeeksStreak}w streak',
                        color: const Color(0xFF34D399),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${log.sessions.length} sessions logged  |  ${exerciseNames.length} exercises tracked',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (overview.totalPlannedSessions > 0) ...[
                  const SizedBox(height: 10),
                  Text(
                    '${overview.sessionsLogged} / ${overview.totalPlannedSessions} planned (${overview.completionPercent}%)',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value:
                          (overview.sessionsLogged /
                                  overview.totalPlannedSessions)
                              .clamp(0.0, 1.0),
                      minHeight: 8,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in overview.profileCounts.entries)
                      _CountChip(
                        label:
                            '${_labelForProfile(program, entry.key)}: ${entry.value} (${overview.profilePercentages[entry.key] ?? 0}%)',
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
                  _ExerciseStatStrip(
                    hasNumericLoad: hasNumericLoad,
                    bestLoad: bestLoad,
                    bestE1Rm: bestE1Rm,
                    bestVolume: bestVolume,
                    bestReps: bestReps,
                    sessionCount: points.length,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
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
                        label: const Text('Volume (kg)'),
                        selected: effectiveMetric == _ChartMetric.totalVolumeKg,
                        onSelected: (selected) {
                          if (selected && hasNumericLoad) {
                            setState(
                              () => _metric = _ChartMetric.totalVolumeKg,
                            );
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
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      'W${point.week}  (${point.date})',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    if (point.isPr) const _PrBadge(),
                                  ],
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

  double? _valueForPoint(ExerciseProgressPoint p) {
    return switch (metric) {
      _ChartMetric.topLoadKg => p.topLoadKg,
      _ChartMetric.totalVolumeKg => p.totalVolumeKg,
      _ChartMetric.totalReps => p.totalReps.toDouble(),
    };
  }

  String _metricTooltipLine(ExerciseProgressPoint p) {
    return switch (metric) {
      _ChartMetric.topLoadKg => '${p.repsText} @ ${p.loadText}',
      _ChartMetric.totalVolumeKg =>
        p.totalVolumeKg != null
            ? 'Volume: ${_fmtKg(p.totalVolumeKg!)} kg'
            : '${p.repsText} @ ${p.loadText}',
      _ChartMetric.totalReps => '${p.totalReps} total reps',
    };
  }

  @override
  Widget build(BuildContext context) {
    final spots = <FlSpot>[];
    final validPoints = <ExerciseProgressPoint>[];

    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final value = _valueForPoint(p);
      if (value != null) {
        spots.add(FlSpot(i.toDouble(), value));
        validPoints.add(p);
      }
    }

    if (spots.isEmpty) {
      return Center(
        child: Text(
          metric == _ChartMetric.totalReps ? 'No rep entries logged yet.' : 'No numeric load logged yet. Switch to Total Reps for bodyweight movements.',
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
              reservedSize: 46,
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
                  'W${pt.week} (${pt.date})\n${_metricTooltipLine(pt)}',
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

class _ExerciseStatStrip extends StatelessWidget {
  const _ExerciseStatStrip({
    required this.hasNumericLoad,
    required this.bestLoad,
    required this.bestE1Rm,
    required this.bestVolume,
    required this.bestReps,
    required this.sessionCount,
  });

  final bool hasNumericLoad;
  final double? bestLoad;
  final double? bestE1Rm;
  final double? bestVolume;
  final int bestReps;
  final int sessionCount;

  @override
  Widget build(BuildContext context) {
    if (!hasNumericLoad) {
      return Row(
        children: [
          Expanded(
            child: _StatTile(label: 'Best Reps', value: '$bestReps reps'),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _StatTile(label: 'Sessions', value: '$sessionCount'),
          ),
        ],
      );
    }

    final est3Rm = estimateRepMaxFrom1Rm(bestE1Rm, 3);
    final est5Rm = estimateRepMaxFrom1Rm(bestE1Rm, 5);

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _StatTile(
                label: 'Best Load',
                value: bestLoad != null ? '${_fmtKg(bestLoad!)} kg' : '-',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatTile(
                label: 'Best Volume',
                value: bestVolume != null ? '${_fmtKg(bestVolume!)} kg' : '-',
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _StatTile(
                label: 'Est. 1RM',
                value: bestE1Rm != null ? '${_fmtKg(bestE1Rm!)} kg' : '-',
                highlighted: true,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatTile(
                label: 'Est. 3RM',
                value: est3Rm != null ? '${_fmtKg(est3Rm)} kg' : '-',
                highlighted: true,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatTile(
                label: 'Est. 5RM',
                value: est5Rm != null ? '${_fmtKg(est5Rm)} kg' : '-',
                highlighted: true,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    this.highlighted = false,
  });

  final String label;
  final String value;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFF38BDF8);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: highlighted
            ? accent.withValues(alpha: 0.12)
            : const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlighted
              ? accent.withValues(alpha: 0.5)
              : const Color(0xFF334155),
        ),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: highlighted ? accent : null,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _PrBadge extends StatelessWidget {
  const _PrBadge();

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFF59E0B);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: gold.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: gold.withValues(alpha: 0.7)),
      ),
      child: Text(
        'PR',
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: gold, fontWeight: FontWeight.w700, fontSize: 10),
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
