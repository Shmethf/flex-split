import 'package:material_ui/material_ui.dart';

import '../models/workout_models.dart';
import '../state/tracker_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/settings_dialog.dart';

class ScheduleGridScreen extends StatelessWidget {
  const ScheduleGridScreen({super.key, required this.controller});

  final TrackerController controller;

  Map<String, _ProfileMeta> _profileMetaMap(ProgramData program) {
    final map = <String, _ProfileMeta>{};
    for (var i = 0; i < program.availableProfiles.length; i++) {
      final spec = program.availableProfiles[i];
      map[spec.key] = _ProfileMeta(
        label: spec.label,
        color: AppTheme.profileColorForIndex(i),
      );
    }
    return map;
  }

  _ProfileMeta _resolveProfile(Map<String, _ProfileMeta> metaMap, String key) {
    return metaMap[key] ??
        _ProfileMeta(
          label: key,
          color: AppTheme.profileColorForIndex(key.hashCode),
        );
  }

  @override
  Widget build(BuildContext context) {
    final program = controller.program;
    if (program == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off, size: 40),
                  const SizedBox(height: 12),
                  Text(
                    'No program loaded yet',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Connect to your FlexSplit backend in Settings and tap Sync.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () {
                      showDialog<void>(
                        context: context,
                        builder: (_) => SettingsDialog(controller: controller),
                      );
                    },
                    icon: const Icon(Icons.settings),
                    label: const Text('Open Settings'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final metaMap = _profileMetaMap(program);
    final sessions = controller.workoutLog.sessions;
    final pendingKeys = controller.pendingSyncKeys;

    var totalSlots = 0;
    var completedSlots = 0;
    for (final week in program.weeks) {
      for (final day in week.days) {
        totalSlots++;
        final key = 'w${week.week}_${day.dayKey}';
        if (sessions.containsKey(key)) {
          completedSlots++;
        }
      }
    }
    final progress = totalSlots == 0 ? 0.0 : completedSlots / totalSlots;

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
                        program.programName,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    Text(
                      '$completedSlots / $totalSlots sessions completed',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 8,
                    backgroundColor: const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final profile in program.availableProfiles)
                      _LegendChip(
                        label: profile.label,
                        color: _resolveProfile(metaMap, profile.key).color,
                      ),
                    const _LegendChip(
                      label: 'Pending',
                      color: Color(0xFF64748B),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final week in program.weeks) ...[
          _WeekCard(
            week: week,
            sessions: sessions,
            pendingKeys: pendingKeys,
            resolveProfile: (key) => _resolveProfile(metaMap, key),
            onDayTap: (day, record) {
              _showDayPreviewSheet(
                context,
                program: program,
                week: week.week,
                day: day,
                record: record,
                resolveProfile: (key) => _resolveProfile(metaMap, key),
              );
            },
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  void _showDayPreviewSheet(
    BuildContext context, {
    required ProgramData program,
    required int week,
    required DaySpec day,
    required SessionRecord? record,
    required _ProfileMeta Function(String key) resolveProfile,
  }) {
    final fallbackProfileKey = program.availableProfiles.isNotEmpty
        ? program.availableProfiles.first.key
        : (day.profiles.keys.isNotEmpty ? day.profiles.keys.first : '');
    final activeProfileKey = record?.profile ?? fallbackProfileKey;
    final meta = resolveProfile(activeProfileKey);
    final prescribed = day.profiles[activeProfileKey] ?? const [];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Week $week - ${day.label}',
                          style: Theme.of(sheetContext).textTheme.titleLarge,
                        ),
                      ),
                      _ProfileBadge(label: meta.label, color: meta.color),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    record != null
                        ? 'Logged on ${record.date}${record.startTime != null ? ' at ${record.startTime}' : ''}'
                        : 'Pending session (previewing ${meta.label})',
                    style: Theme.of(sheetContext).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 16),
                  if (record != null) ...[
                    for (final ex in record.exercises)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    ex.exerciseName,
                                    style: Theme.of(sheetContext)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                  Text(
                                    ex.target ?? '-',
                                    style: Theme.of(sheetContext)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '${ex.repsText} @ ${ex.loadText}',
                              style: Theme.of(sheetContext).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    if (record.sessionNotes != null &&
                        record.sessionNotes!.trim().isNotEmpty) ...[
                      const Divider(),
                      Text(
                        record.sessionNotes!,
                        style: Theme.of(sheetContext).textTheme.bodySmall,
                      ),
                    ],
                  ] else ...[
                    for (final ex in prescribed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                ex.name,
                                style: Theme.of(sheetContext)
                                    .textTheme
                                    .bodyMedium,
                              ),
                            ),
                            Text(
                              '${ex.workingSets ?? '-'} x ${ex.targetReps ?? '-'}',
                              style: Theme.of(sheetContext).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ProfileMeta {
  const _ProfileMeta({required this.label, required this.color});

  final String label;
  final Color color;
}

class _LegendChip extends StatelessWidget {
  const _LegendChip({required this.label, required this.color});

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
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }
}

class _ProfileBadge extends StatelessWidget {
  const _ProfileBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }
}

class _WeekCard extends StatelessWidget {
  const _WeekCard({
    required this.week,
    required this.sessions,
    required this.pendingKeys,
    required this.resolveProfile,
    required this.onDayTap,
  });

  final WeekSpec week;
  final Map<String, SessionRecord> sessions;
  final Set<String> pendingKeys;
  final _ProfileMeta Function(String key) resolveProfile;
  final void Function(DaySpec day, SessionRecord? record) onDayTap;

  @override
  Widget build(BuildContext context) {
    final doneCount = week.days
        .where((d) => sessions.containsKey('w${week.week}_${d.dayKey}'))
        .length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Week ${week.week}',
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$doneCount/${week.days.length}',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 10.0;
                final columns = constraints.maxWidth >= 720 ? 4 : 2;
                final tileWidth =
                    (constraints.maxWidth - (spacing * (columns - 1))) /
                    columns;

                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (final day in week.days)
                      SizedBox(
                        width: tileWidth,
                        child: _DayTile(
                          day: day,
                          record: sessions['w${week.week}_${day.dayKey}'],
                          isPendingSync: pendingKeys.contains(
                            'w${week.week}_${day.dayKey}',
                          ),
                          resolveProfile: resolveProfile,
                          onTap: () => onDayTap(
                            day,
                            sessions['w${week.week}_${day.dayKey}'],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile({
    required this.day,
    required this.record,
    required this.isPendingSync,
    required this.resolveProfile,
    required this.onTap,
  });

  final DaySpec day;
  final SessionRecord? record;
  final bool isPendingSync;
  final _ProfileMeta Function(String key) resolveProfile;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final completed = record != null;
    final meta = completed ? resolveProfile(record!.profile) : null;
    final borderColor = completed
        ? meta!.color.withValues(alpha: 0.75)
        : const Color(0xFF334155);
    final bgColor = completed
        ? meta!.color.withValues(alpha: 0.12)
        : const Color(0xFF0F172A);

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor, width: completed ? 1.5 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      day.label,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (isPendingSync)
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFBBF24),
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (completed) ...[
                _ProfileBadge(label: meta!.label, color: meta.color),
                const SizedBox(height: 6),
                Text(
                  '${record!.date}  (${record!.exercises.length} ex)',
                  style: Theme.of(context).textTheme.labelSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ] else ...[
                const _ProfileBadge(label: 'Pending', color: Color(0xFF64748B)),
                const SizedBox(height: 6),
                Text(
                  'Tap to preview',
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: const Color(0xFF64748B)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
