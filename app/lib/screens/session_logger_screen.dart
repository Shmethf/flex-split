import 'dart:async';

import 'package:flutter/services.dart';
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

String formatRestDuration(int totalSeconds) {
  final clamped = totalSeconds < 0 ? 0 : totalSeconds;
  final mins = (clamped ~/ 60).toString().padLeft(2, '0');
  final secs = (clamped % 60).toString().padLeft(2, '0');
  return '$mins:$secs';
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

  Timer? _restTimer;
  int _restSecondsLeft = 0;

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
    _restTimer?.cancel();
    _dateController.dispose();
    _timeController.dispose();
    _notesController.dispose();
    for (final ex in _exercises) {
      ex.dispose();
    }
    super.dispose();
  }

  void _startRestTimer(int seconds) {
    _restTimer?.cancel();
    setState(() => _restSecondsLeft = seconds);
    _restTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_restSecondsLeft <= 1) {
        timer.cancel();
        setState(() => _restSecondsLeft = 0);
      } else {
        setState(() => _restSecondsLeft--);
      }
    });
  }

  void _stopRestTimer() {
    _restTimer?.cancel();
    setState(() => _restSecondsLeft = 0);
  }

  void _addRestSeconds(int delta) {
    if (_restSecondsLeft <= 0) {
      _startRestTimer(delta);
    } else {
      setState(() => _restSecondsLeft += delta);
    }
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

  Future<void> _pickDate() async {
    final initial =
        DateTime.tryParse(_dateController.text.trim()) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() {
        _dateController.text =
            '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      });
    }
  }

  Future<void> _pickTime() async {
    final parts = _timeController.text.trim().split(':');
    final initial = (parts.length == 2)
        ? TimeOfDay(
            hour: (int.tryParse(parts[0]) ?? 18).clamp(0, 23),
            minute: (int.tryParse(parts[1]) ?? 0).clamp(0, 59),
          )
        : TimeOfDay.now();
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null && mounted) {
      setState(() {
        _timeController.text =
            '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      });
    }
  }

  Future<void> _showAddExerciseDialog() async {
    final result = await showDialog<({String name, String target})>(
      context: context,
      builder: (_) => const _AddExerciseDialog(),
    );
    if (result != null && result.name.isNotEmpty && mounted) {
      setState(() {
        _exercises.add(
          _EditableExercise(
            name: result.name,
            target: result.target.isEmpty ? null : result.target,
            loadText: '',
            repsText: '',
            rpeText: '',
          ),
        );
      });
    }
  }

  void _removeExercise(int index) {
    setState(() {
      final removed = _exercises.removeAt(index);
      removed.dispose();
    });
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
    final options = <String>[
      if (exercise.spec?.sub1 != null && exercise.spec!.sub1!.trim().isNotEmpty)
        exercise.spec!.sub1!,
      if (exercise.spec?.sub2 != null && exercise.spec!.sub2!.trim().isNotEmpty)
        exercise.spec!.sub2!,
    ];

    final chosen = await showDialog<String>(
      context: context,
      builder: (_) =>
          _SwapExerciseDialog(initialName: exercise.name, options: options),
    );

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
    final dateText = _dateController.text.trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(dateText) ||
        DateTime.tryParse(dateText) == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid date (YYYY-MM-DD)')),
      );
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
        title: Text(
          'Week ${widget.week} - ${widget.day.label}',
          overflow: TextOverflow.ellipsis,
        ),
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
          _buildRestTimerCard(context),
          const SizedBox(height: 12),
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
                          decoration: InputDecoration(
                            labelText: 'Date',
                            border: const OutlineInputBorder(),
                            isDense: true,
                            suffixIcon: IconButton(
                              tooltip: 'Pick date',
                              icon: const Icon(Icons.calendar_today, size: 18),
                              onPressed: _pickDate,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _timeController,
                          decoration: InputDecoration(
                            labelText: 'Start Time',
                            border: const OutlineInputBorder(),
                            isDense: true,
                            suffixIcon: IconButton(
                              tooltip: 'Pick time',
                              icon: const Icon(Icons.access_time, size: 18),
                              onPressed: _pickTime,
                            ),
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
          OutlinedButton.icon(
            onPressed: _showAddExerciseDialog,
            icon: const Icon(Icons.add),
            label: const Text('Add Exercise'),
          ),
          const SizedBox(height: 12),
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

  Widget _buildRestTimerCard(BuildContext context) {
    final active = _restSecondsLeft > 0;
    return Card(
      color: active ? const Color(0xFF0C2A47) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Icon(Icons.timer_outlined, size: 20),
            Text(
              active ? formatRestDuration(_restSecondsLeft) : 'Rest Timer',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: active ? const Color(0xFF38BDF8) : null,
              ),
            ),
            ActionChip(
              label: const Text('90s'),
              onPressed: () => _startRestTimer(90),
            ),
            ActionChip(
              label: const Text('2m'),
              onPressed: () => _startRestTimer(120),
            ),
            ActionChip(
              label: const Text('3m'),
              onPressed: () => _startRestTimer(180),
            ),
            if (active) ...[
              ActionChip(
                label: const Text('+30s'),
                onPressed: () => _addRestSeconds(30),
              ),
              ActionChip(label: const Text('Stop'), onPressed: _stopRestTimer),
            ],
          ],
        ),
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
                IconButton(
                  tooltip: 'Remove exercise',
                  icon: const Icon(Icons.delete_outline, size: 20),
                  onPressed: () => _removeExercise(index),
                ),
              ],
            ),
            if (prevEx != null && prevSession != null) ...[
              const SizedBox(height: 6),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () {
                  setState(() {
                    item.loadController.text = prevEx.loadText;
                    item.repsController.text = prevEx.repsText;
                  });
                },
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
                          'Prev (W${prevSession.week}): ${prevEx.repsText} @ ${prevEx.loadText} (tap to fill)',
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

class _AddExerciseDialog extends StatefulWidget {
  const _AddExerciseDialog();

  @override
  State<_AddExerciseDialog> createState() => _AddExerciseDialogState();
}

class _AddExerciseDialogState extends State<_AddExerciseDialog> {
  final _nameController = TextEditingController();
  final _targetController = TextEditingController(text: '2 x 10-12');

  @override
  void dispose() {
    _nameController.dispose();
    _targetController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
      },
      child: Focus(
        autofocus: true,
        child: AlertDialog(
          title: const Text('Add Exercise'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _nameController,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Exercise name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _targetController,
                  decoration: const InputDecoration(
                    labelText: 'Target (e.g. 2 x 10-12)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final name = _nameController.text.trim();
                final target = _targetController.text.trim();
                Navigator.of(context)
                    .pop(name.isEmpty ? null : (name: name, target: target));
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SwapExerciseDialog extends StatefulWidget {
  const _SwapExerciseDialog({required this.initialName, required this.options});

  final String initialName;
  final List<String> options;

  @override
  State<_SwapExerciseDialog> createState() => _SwapExerciseDialogState();
}

class _SwapExerciseDialogState extends State<_SwapExerciseDialog> {
  late final TextEditingController _customController;

  @override
  void initState() {
    super.initState();
    _customController = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
      },
      child: Focus(
        autofocus: true,
        child: AlertDialog(
          title: const Text('Swap Exercise'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final opt in widget.options)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(opt),
                      child: Text(opt, textAlign: TextAlign.center),
                    ),
                  ),
                const SizedBox(height: 6),
                TextField(
                  controller: _customController,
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
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final text = _customController.text.trim();
                Navigator.of(context).pop(text.isEmpty ? null : text);
              },
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
  }
}
