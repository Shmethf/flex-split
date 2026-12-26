import 'package:material_ui/material_ui.dart';

import '../../models/workout_models.dart';

String _formatRecordedLoad(double value) {
  return value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
}

String previousLoadHintForSet(ExerciseLog? prevEx, int setIndex) {
  if (prevEx == null) {
    return '';
  }
  final trimmed = prevEx.loadText.trim();
  if (trimmed.isNotEmpty && trimmed != '-') {
    final tokens = trimmed
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (tokens.isNotEmpty) {
      return setIndex < tokens.length ? tokens[setIndex] : tokens.last;
    }
  }
  if (prevEx.sets.isNotEmpty) {
    final start = setIndex < prevEx.sets.length
        ? setIndex
        : prevEx.sets.length - 1;
    for (var j = start; j >= 0; j--) {
      final loadKg = prevEx.sets[j].loadKg;
      if (loadKg != null) {
        return _formatRecordedLoad(loadKg);
      }
    }
  }
  return '';
}

class EditableSetRow {
  EditableSetRow({String loadText = '', String repsText = ''})
    : loadController = TextEditingController(text: loadText),
      repsController = TextEditingController(text: repsText);

  final TextEditingController loadController;
  final TextEditingController repsController;

  void dispose() {
    loadController.dispose();
    repsController.dispose();
  }
}

class EditableSessionExercise {
  EditableSessionExercise({
    required this.name,
    this.profileOverride,
    this.target,
    this.mode,
    this.spec,
    required List<EditableSetRow> setRows,
    required String rpeText,
  }) : setRows = setRows.isNotEmpty ? setRows : [EditableSetRow()],
       rpeController = TextEditingController(text: rpeText);

  String name;
  String? profileOverride;
  String? target;
  String? mode;
  ExerciseSpec? spec;
  final List<EditableSetRow> setRows;
  final TextEditingController rpeController;

  String get expectedRepsHint {
    final specReps = spec?.targetReps?.trim();
    if (specReps != null && specReps.isNotEmpty) {
      return specReps;
    }
    final t = target?.trim();
    if (t != null && t.isNotEmpty) {
      final match = RegExp(r'[xX]\s*(.+)$').firstMatch(t);
      if (match != null) {
        final extracted = match.group(1)?.trim();
        if (extracted != null && extracted.isNotEmpty) {
          return extracted;
        }
      }
    }
    return 'Reps';
  }

  String effectiveLoadForRow(int index) {
    final upper = index >= setRows.length ? setRows.length - 1 : index;
    for (var j = upper; j >= 0; j--) {
      final text = setRows[j].loadController.text.trim();
      if (text.isNotEmpty) {
        return text;
      }
    }
    return '';
  }

  void replaceSetRows(List<EditableSetRow> nextRows) {
    for (final row in setRows) {
      row.dispose();
    }
    setRows.clear();
    if (nextRows.isEmpty) {
      setRows.add(EditableSetRow());
    } else {
      setRows.addAll(nextRows);
    }
  }

  void dispose() {
    for (final row in setRows) {
      row.dispose();
    }
    rpeController.dispose();
  }
}

class SessionExerciseCard extends StatelessWidget {
  const SessionExerciseCard({
    super.key,
    required this.item,
    required this.prevSession,
    required this.prevExercise,
    required this.profiles,
    required this.onSwap,
    required this.onRemove,
    required this.onFieldChanged,
    required this.onApplyPrevious,
    required this.onAdjustLoad,
    required this.onAddSet,
    required this.onRemoveSet,
    required this.onProfileOverrideChanged,
  });

  final EditableSessionExercise item;
  final SessionRecord? prevSession;
  final ExerciseLog? prevExercise;
  final List<ProfileSpec> profiles;
  final VoidCallback onSwap;
  final VoidCallback onRemove;
  final VoidCallback onFieldChanged;
  final VoidCallback onApplyPrevious;
  final ValueChanged<double> onAdjustLoad;
  final VoidCallback onAddSet;
  final ValueChanged<int> onRemoveSet;
  final ValueChanged<String?> onProfileOverrideChanged;

  @override
  Widget build(BuildContext context) {
    final spec = item.spec;
    final prevEx = prevExercise;
    final prev = prevSession;
    final expectedReps = item.expectedRepsHint;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${item.target ?? '-'}${item.mode != null ? '  |  ${item.mode}' : ''}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: onSwap,
                  icon: const Icon(Icons.swap_horiz, size: 18),
                  label: const Text('Swap'),
                ),
                IconButton(
                  tooltip: 'Remove exercise',
                  icon: const Icon(Icons.delete_outline, size: 20),
                  onPressed: onRemove,
                ),
              ],
            ),
            if (prevEx != null && prev != null) ...[
              const SizedBox(height: 6),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: onApplyPrevious,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.content_copy,
                        size: 13,
                        color: Color(0xFF38BDF8),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Prev (W${prev.week}): ${prevEx.repsText} @ ${prevEx.loadText} (tap to fill)',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: const Color(0xFF38BDF8)),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                SizedBox(
                  width: 34,
                  child: Text(
                    'Set',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 3,
                  child: Text(
                    'Load',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Reps',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
                const SizedBox(width: 32),
              ],
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < item.setRows.length; i++) ...[
              Builder(
                builder: (_) {
                  final row = item.setRows[i];
                  final currentPrevLoad = i > 0
                      ? item.effectiveLoadForRow(i - 1)
                      : '';
                  final recordedPrevLoad = previousLoadHintForSet(prevEx, i);
                  final loadHint = currentPrevLoad.isNotEmpty
                      ? currentPrevLoad
                      : (recordedPrevLoad.isNotEmpty
                            ? recordedPrevLoad
                            : (i == 0 ? '10 kg, BW' : 'Same as prev'));
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 34,
                          child: Text(
                            '#${i + 1}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          flex: 3,
                          child: TextField(
                            key: Key('set_${i}_load'),
                            controller: row.loadController,
                            onChanged: (_) => onFieldChanged(),
                            decoration: InputDecoration(
                              hintText: loadHint,
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            key: Key('set_${i}_reps'),
                            controller: row.repsController,
                            onChanged: (_) => onFieldChanged(),
                            decoration: InputDecoration(
                              hintText: expectedReps,
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 32,
                          child: IconButton(
                            key: Key('set_${i}_remove'),
                            tooltip: 'Remove set',
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: item.setRows.length > 1
                                ? () => onRemoveSet(i)
                                : null,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.add, size: 16),
                  label: const Text('Add Set'),
                  onPressed: onAddSet,
                ),
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  label: const Text('-2.5 kg'),
                  onPressed: () => onAdjustLoad(-2.5),
                ),
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  label: const Text('+2.5 kg'),
                  onPressed: () => onAdjustLoad(2.5),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 1,
                  child: TextField(
                    controller: item.rpeController,
                    onChanged: (_) => onFieldChanged(),
                    decoration: const InputDecoration(
                      labelText: 'RPE',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<String?>(
                    initialValue: item.profileOverride,
                    decoration: const InputDecoration(
                      labelText: 'Profile Override',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Same as day'),
                      ),
                      for (final p in profiles)
                        DropdownMenuItem<String?>(
                          value: p.key,
                          child: Text(p.label),
                        ),
                    ],
                    onChanged: onProfileOverrideChanged,
                  ),
                ),
              ],
            ),
            if (spec != null) ...[
              const SizedBox(height: 4),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  'Setup & Cues',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (spec.warmupSets != null)
                            Text('Warm-up sets: ${spec.warmupSets}'),
                          if (spec.rest != null) Text('Rest: ${spec.rest}'),
                          if (spec.sub1 != null) Text('Sub 1: ${spec.sub1}'),
                          if (spec.sub2 != null) Text('Sub 2: ${spec.sub2}'),
                          if (spec.notes != null) ...[
                            const SizedBox(height: 4),
                            Text(spec.notes!),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
