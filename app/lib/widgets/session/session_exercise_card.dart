import 'package:material_ui/material_ui.dart';

import '../../models/workout_models.dart';

class EditableSessionExercise {
  EditableSessionExercise({
    required this.name,
    this.profileOverride,
    this.target,
    this.mode,
    this.spec,
    required String loadText,
    required String repsText,
    required String rpeText,
  }) : loadController = TextEditingController(text: loadText),
       repsController = TextEditingController(text: repsText),
       rpeController = TextEditingController(text: rpeText);

  String name;
  String? profileOverride;
  String? target;
  String? mode;
  ExerciseSpec? spec;
  final TextEditingController loadController;
  final TextEditingController repsController;
  final TextEditingController rpeController;

  void dispose() {
    loadController.dispose();
    repsController.dispose();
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
  final ValueChanged<String?> onProfileOverrideChanged;

  @override
  Widget build(BuildContext context) {
    final spec = item.spec;
    final prevEx = prevExercise;
    final prev = prevSession;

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
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: item.loadController,
                    onChanged: (_) => onFieldChanged(),
                    decoration: const InputDecoration(
                      labelText: 'Load',
                      hintText: '10 kg/cable, BW',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: item.repsController,
                    onChanged: (_) => onFieldChanged(),
                    decoration: const InputDecoration(
                      labelText: 'Reps',
                      hintText: '10, 10',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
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
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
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
            DropdownButtonFormField<String?>(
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
                  DropdownMenuItem<String?>(value: p.key, child: Text(p.label)),
              ],
              onChanged: onProfileOverrideChanged,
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
