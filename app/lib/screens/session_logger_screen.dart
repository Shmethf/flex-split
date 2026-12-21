import 'package:material_ui/material_ui.dart';

import '../models/workout_models.dart';
import '../state/tracker_controller.dart';
import '../theme/app_theme.dart';

List<SetEntry> parseSetEntries(String loadText, String repsText) {
  final loadLower = loadText.trim().toLowerCase();
  double? loadKg;
  if (loadLower.isNotEmpty && !loadLower.startsWith('bw')) {
    final match = RegExp(r'\d+(?:\.\d+)?').firstMatch(loadLower);
    if (match != null) {
      loadKg = double.tryParse(match.group(0)!);
    }
  }

  final hasDrop =
      repsText.toLowerCase().contains('drop') || loadLower.contains('drop');
  final repMatches = RegExp(r'\d+').allMatches(repsText).toList();
  final sets = <SetEntry>[];
  for (var i = 0; i < repMatches.length; i++) {
    final reps = int.tryParse(repMatches[i].group(0)!);
    sets.add(
      SetEntry(setNumber: i + 1, loadKg: loadKg, reps: reps, isDropSet: false),
    );
  }
  if (hasDrop) {
    sets.add(
      SetEntry(
        setNumber: sets.length + 1,
        loadKg: null,
        reps: null,
        isDropSet: true,
      ),
    );
  }
  return sets;
}

class SessionLoggerScreen extends StatefulWidget {
  const SessionLoggerScreen({
    super.key,
    required this.controller,
    required this.program,
    required this.week,
    required this.day,
  });

  final TrackerController controller;
  final ProgramData program;
  final int week;
  final DaySpec day;

  @override
  State<SessionLoggerScreen> createState() => _SessionLoggerScreenState();
}

class _EditableExercise {
  _EditableExercise({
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

class _SessionLoggerScreenState extends State<SessionLoggerScreen> {
  late final bool _isExistingSession;
  late String _selectedProfile;
  late final TextEditingController _dateController;
  late final TextEditingController _timeController;
  late final TextEditingController _notesController;
  final List<_EditableExercise> _exercises = [];
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final key = 'w${widget.week}_${widget.day.dayKey}';
    final existing = widget.controller.workoutLog.sessions[key];
    _isExistingSession = existing != null;

    final now = DateTime.now();
    final defaultDate =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final defaultTime =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    final fallbackProfile = widget.program.availableProfiles.isNotEmpty
        ? widget.program.availableProfiles.first.key
        : (widget.day.profiles.keys.isNotEmpty
              ? widget.day.profiles.keys.first
              : 'default');

    _selectedProfile = existing?.profile ?? fallbackProfile;
    _dateController = TextEditingController(
      text: existing?.date ?? defaultDate,
    );
    _timeController = TextEditingController(
      text: existing?.startTime ?? defaultTime,
    );
    _notesController = TextEditingController(
      text: existing?.sessionNotes ?? '',
    );

    if (existing != null) {
      final specs = widget.day.profiles[_selectedProfile] ?? const [];
      for (var i = 0; i < existing.exercises.length; i++) {
        final ex = existing.exercises[i];
        _exercises.add(
          _EditableExercise(
            name: ex.exerciseName,
            profileOverride: ex.profileOverride,
            target: ex.target,
            mode: ex.mode,
            spec: i < specs.length ? specs[i] : null,
            loadText: ex.loadText,
            repsText: ex.repsText,
            rpeText: ex.rpe ?? '',
          ),
        );
      }
    } else {
      _loadExercisesFromProfile(_selectedProfile);
    }
  }

  @override
  void dispose() {
    _dateController.dispose();
    _timeController.dispose();
    _notesController.dispose();
    for (final ex in _exercises) {
      ex.dispose();
    }
    super.dispose();
  }

  void _loadExercisesFromProfile(String profileKey) {
    for (final ex in _exercises) {
      ex.dispose();
    }
    _exercises.clear();

    final specs = widget.day.profiles[profileKey] ?? const [];
    for (final spec in specs) {
      final target =
          '${spec.workingSets ?? 1} x ${spec.targetReps ?? 'target'}';
      _exercises.add(
        _EditableExercise(
          name: spec.name,
          target: target,
          mode: spec.mode,
          spec: spec,
          loadText: '',
          repsText: '',
          rpeText: spec.targetRpe ?? '',
        ),
      );
    }
  }

  SessionRecord? _findPreviousWeekSession() {
    SessionRecord? latest;
    for (final session in widget.controller.workoutLog.sessions.values) {
      if (session.dayKey == widget.day.dayKey && session.week < widget.week) {
        if (latest == null || session.week > latest.week) {
          latest = session;
        }
      }
    }
    return latest;
  }

  ExerciseLog? _matchPreviousExercise(
    SessionRecord? prev,
    int index,
    String currentName,
  ) {
    if (prev == null) {
      return null;
    }
    final normalized = currentName.trim().toLowerCase();
    for (final ex in prev.exercises) {
      if (ex.exerciseName.trim().toLowerCase() == normalized) {
        return ex;
      }
    }
    if (index < prev.exercises.length) {
      return prev.exercises[index];
    }
    return null;
  }

  Future<void> _showSwapDialog(_EditableExercise exercise) async {
    final customController = TextEditingController(text: exercise.name);
    final options = <String>[
      if (exercise.spec?.sub1 != null && exercise.spec!.sub1!.trim().isNotEmpty)
        exercise.spec!.sub1!,
      if (exercise.spec?.sub2 != null && exercise.spec!.sub2!.trim().isNotEmpty)
        exercise.spec!.sub2!,
    ];

    final chosen = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Swap Exercise'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final opt in options)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(dialogContext).pop(opt),
                      child: Text(opt, textAlign: TextAlign.center),
                    ),
                  ),
                const SizedBox(height: 6),
                TextField(
                  controller: customController,
                  decoration: const InputDecoration(
                    labelText: 'Custom exercise name',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final text = customController.text.trim();
                Navigator.of(dialogContext).pop(text.isEmpty ? null : text);
              },
              child: const Text('Apply'),
            ),
          ],
        );
      },
    );
    customController.dispose();

    if (chosen != null && mounted) {
      setState(() {
        exercise.name = chosen;
      });
    }
  }

  Future<void> _saveSession() async {
    if (_isSaving) {
      return;
    }
    setState(() => _isSaving = true);

    final exercises = <ExerciseLog>[];
    for (final item in _exercises) {
      final loadText = item.loadController.text.trim();
      final repsText = item.repsController.text.trim();
      final rpeText = item.rpeController.text.trim();
      exercises.add(
        ExerciseLog(
          exerciseName: item.name,
          profileOverride: item.profileOverride,
          target: item.target,
          mode: item.mode,
          loadText: loadText.isEmpty ? '-' : loadText,
          repsText: repsText.isEmpty ? '-' : repsText,
          sets: parseSetEntries(loadText, repsText),
          rpe: rpeText.isEmpty ? null : rpeText,
          notes: null,
        ),
      );
    }

    final record = SessionRecord(
      week: widget.week,
      dayKey: widget.day.dayKey,
      profile: _selectedProfile,
      date: _dateController.text.trim(),
      startTime: _timeController.text.trim().isEmpty
          ? null
          : _timeController.text.trim(),
      updatedAt: DateTime.now().toUtc(),
      sessionNotes: _notesController.text.trim().isEmpty
          ? null
          : _notesController.text.trim(),
      exercises: exercises,
    );

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    await widget.controller.saveSession(record);

    if (mounted) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Saved Week ${widget.week} ${widget.day.label} (${widget.controller.isOnline ? 'synced' : 'offline pending sync'})',
          ),
        ),
      );
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final prevSession = _findPreviousWeekSession();
    final profiles = widget.program.availableProfiles;

    return Scaffold(
      appBar: AppBar(
        title: Text('Week ${widget.week} - ${widget.day.label}'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _isSaving ? null : _saveSession,
              icon: const Icon(Icons.save),
              label: const Text('Save'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Training Profile',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < profiles.length; i++)
                        ChoiceChip(
                          label: Text(profiles[i].label),
                          selected: _selectedProfile == profiles[i].key,
                          selectedColor: AppTheme.profileColorForIndex(i)
                              .withValues(alpha: 0.25),
                          onSelected: (selected) {
                            if (!selected ||
                                _selectedProfile == profiles[i].key) {
                              return;
                            }
                            setState(() {
                              _selectedProfile = profiles[i].key;
                              if (!_isExistingSession) {
                                _loadExercisesFromProfile(_selectedProfile);
                              }
                            });
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _dateController,
                          decoration: const InputDecoration(
                            labelText: 'Date (YYYY-MM-DD)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _timeController,
                          decoration: const InputDecoration(
                            labelText: 'Start Time (HH:MM)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _notesController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Session Notes',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < _exercises.length; i++) ...[
            _buildExerciseCard(
              context,
              index: i,
              item: _exercises[i],
              prevSession: prevSession,
              profiles: profiles,
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _isSaving ? null : _saveSession,
            icon: const Icon(Icons.save),
            label: Text(_isSaving ? 'Saving...' : 'Save Session'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildExerciseCard(
    BuildContext context, {
    required int index,
    required _EditableExercise item,
    required SessionRecord? prevSession,
    required List<ProfileSpec> profiles,
  }) {
    final prevEx = _matchPreviousExercise(prevSession, index, item.name);
    final spec = item.spec;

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
                  onPressed: () => _showSwapDialog(item),
                  icon: const Icon(Icons.swap_horiz, size: 18),
                  label: const Text('Swap'),
                ),
              ],
            ),
            if (prevEx != null && prevSession != null) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Prev (W${prevSession.week}): ${prevEx.repsText} @ ${prevEx.loadText}',
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: const Color(0xFF38BDF8)),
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
                    decoration: const InputDecoration(
                      labelText: 'RPE',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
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
              onChanged: (value) {
                setState(() => item.profileOverride = value);
              },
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
