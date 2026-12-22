import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/workout_models.dart';
import '../state/tracker_controller.dart';
import '../widgets/program/program_dialogs.dart';
import '../widgets/program/program_exercise_tile.dart';

String _slugifyKey(String label) {
  final lower = label.trim().toLowerCase();
  final replaced = lower.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
  final stripped = replaced.replaceAll(RegExp(r'^_+|_+$'), '');
  return stripped.isEmpty ? 'item' : stripped;
}

class _EditableProfile {
  _EditableProfile({required this.key, required this.label});

  String key;
  String label;
}

class _EditableDay {
  _EditableDay({
    required this.dayKey,
    required this.label,
    required this.profiles,
  });

  String dayKey;
  String label;
  Map<String, List<ExerciseSpec>> profiles;

  _EditableDay deepCopy() {
    return _EditableDay(
      dayKey: dayKey,
      label: label,
      profiles: profiles.map(
        (key, list) => MapEntry(key, List<ExerciseSpec>.from(list)),
      ),
    );
  }
}

class _EditableWeek {
  _EditableWeek({required this.week, required this.days});

  int week;
  List<_EditableDay> days;
}

class ProgramEditorScreen extends StatefulWidget {
  const ProgramEditorScreen({super.key, required this.controller});

  final TrackerController controller;

  @override
  State<ProgramEditorScreen> createState() => _ProgramEditorScreenState();
}

class _ProgramEditorScreenState extends State<ProgramEditorScreen> {
  late final TextEditingController _nameController;
  late List<_EditableProfile> _profiles;
  late List<_EditableWeek> _weeks;
  int _selectedWeekIdx = 0;
  int _selectedDayIdx = 0;
  String _selectedProfileKey = '';
  bool _isSaving = false;
  bool _isDirty = false;
  int _nextIdSeq = 1;

  @override
  void initState() {
    super.initState();
    final source = widget.controller.program ?? _starterProgram();
    _nameController = TextEditingController(text: source.programName);
    _loadFromProgram(source);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  ProgramData _starterProgram() {
    return const ProgramData(
      schemaVersion: 1,
      programName: 'My Training Program',
      availableProfiles: [ProfileSpec(key: 'gym', label: 'Gym')],
      weeks: [
        WeekSpec(
          week: 1,
          days: [
            DaySpec(dayKey: 'day1', label: 'Day 1', profiles: {'gym': []}),
          ],
        ),
      ],
    );
  }

  void _loadFromProgram(ProgramData program) {
    _nameController.text = program.programName;
    _profiles = program.availableProfiles
        .map((p) => _EditableProfile(key: p.key, label: p.label))
        .toList();
    if (_profiles.isEmpty) {
      _profiles.add(_EditableProfile(key: 'gym', label: 'Gym'));
    }

    _weeks = program.weeks.map((w) {
      return _EditableWeek(
        week: w.week,
        days: w.days.map((d) {
          final map = <String, List<ExerciseSpec>>{};
          d.profiles.forEach((k, list) {
            map[k] = List<ExerciseSpec>.from(list);
          });
          for (final p in _profiles) {
            map.putIfAbsent(p.key, () => []);
          }
          return _EditableDay(dayKey: d.dayKey, label: d.label, profiles: map);
        }).toList(),
      );
    }).toList();

    if (_weeks.isEmpty) {
      _weeks.add(
        _EditableWeek(
          week: 1,
          days: [
            _EditableDay(
              dayKey: 'day1',
              label: 'Day 1',
              profiles: {for (final p in _profiles) p.key: []},
            ),
          ],
        ),
      );
    }

    _selectedWeekIdx = 0;
    _selectedDayIdx = 0;
    _selectedProfileKey = _profiles.first.key;
  }

  ProgramData _buildProgramData() {
    return ProgramData(
      schemaVersion: widget.controller.program?.schemaVersion ?? 1,
      programName: _nameController.text.trim(),
      availableProfiles: _profiles
          .map((p) => ProfileSpec(key: p.key, label: p.label))
          .toList(),
      weeks: _weeks
          .map(
            (w) => WeekSpec(
              week: w.week,
              days: w.days
                  .map(
                    (d) => DaySpec(
                      dayKey: d.dayKey,
                      label: d.label,
                      profiles: {
                        for (final p in _profiles)
                          p.key: List<ExerciseSpec>.from(
                            d.profiles[p.key] ?? const [],
                          ),
                      },
                    ),
                  )
                  .toList(),
            ),
          )
          .toList(),
    );
  }

  void _markDirty() {
    if (!_isDirty) {
      setState(() => _isDirty = true);
    }
  }

  String _uniqueProfileKey(String label) {
    final base = _slugifyKey(label);
    final existing = _profiles.map((p) => p.key).toSet();
    if (!existing.contains(base)) {
      return base;
    }
    var i = 2;
    while (existing.contains('${base}_$i')) {
      i++;
    }
    return '${base}_$i';
  }

  String _uniqueDayKey(_EditableWeek week, String label) {
    final base = _slugifyKey(label);
    final existing = week.days.map((d) => d.dayKey).toSet();
    if (!existing.contains(base)) {
      return base;
    }
    var i = 2;
    while (existing.contains('${base}_$i')) {
      i++;
    }
    return '${base}_$i';
  }

  Future<void> _addProfile() async {
    final label = await showDialog<String>(
      context: context,
      builder: (_) => const ProgramNameDialog(
        title: 'Add Training Profile',
        labelText: 'Profile label (e.g. Calisthenics)',
        confirmLabel: 'Add',
      ),
    );
    if (label == null || label.trim().isEmpty || !mounted) {
      return;
    }
    setState(() {
      final key = _uniqueProfileKey(label);
      _profiles.add(_EditableProfile(key: key, label: label.trim()));
      for (final week in _weeks) {
        for (final day in week.days) {
          day.profiles.putIfAbsent(key, () => []);
        }
      }
      _selectedProfileKey = key;
      _isDirty = true;
    });
  }

  void _deleteProfile(_EditableProfile profile) {
    if (_profiles.length <= 1) {
      return;
    }
    setState(() {
      _profiles.removeWhere((p) => p.key == profile.key);
      for (final week in _weeks) {
        for (final day in week.days) {
          day.profiles.remove(profile.key);
        }
      }
      if (_selectedProfileKey == profile.key) {
        _selectedProfileKey = _profiles.first.key;
      }
      _isDirty = true;
    });
  }

  void _duplicateWeek() {
    final source = _weeks[_selectedWeekIdx];
    final maxWeek = _weeks.map((w) => w.week).reduce(math.max);
    final copy = _EditableWeek(
      week: maxWeek + 1,
      days: source.days.map((d) => d.deepCopy()).toList(),
    );
    setState(() {
      _weeks.add(copy);
      _selectedWeekIdx = _weeks.length - 1;
      _selectedDayIdx = 0;
      _isDirty = true;
    });
  }

  void _deleteCurrentWeek() {
    if (_weeks.length <= 1) {
      return;
    }
    setState(() {
      _weeks.removeAt(_selectedWeekIdx);
      _selectedWeekIdx = _selectedWeekIdx.clamp(0, _weeks.length - 1);
      _selectedDayIdx = 0;
      _isDirty = true;
    });
  }

  Future<void> _addDay() async {
    final label = await showDialog<String>(
      context: context,
      builder: (_) => const ProgramNameDialog(
        title: 'Add Training Day',
        labelText: 'Day label (e.g. Push Day)',
        confirmLabel: 'Add',
      ),
    );
    if (label == null || label.trim().isEmpty || !mounted) {
      return;
    }
    setState(() {
      final week = _weeks[_selectedWeekIdx];
      final key = _uniqueDayKey(week, label);
      week.days.add(
        _EditableDay(
          dayKey: key,
          label: label.trim(),
          profiles: {for (final p in _profiles) p.key: []},
        ),
      );
      _selectedDayIdx = week.days.length - 1;
      _isDirty = true;
    });
  }

  Future<void> _addOrEditExercise({int? editIndex}) async {
    final currentDay = _weeks[_selectedWeekIdx].days[_selectedDayIdx];
    final list = currentDay.profiles.putIfAbsent(_selectedProfileKey, () => []);
    final initial = editIndex != null ? list[editIndex] : null;
    final result = await showDialog<ExerciseSpec>(
      context: context,
      builder: (_) => ExerciseSpecDialog(
        initial: initial,
        generatedId:
            'w${_weeks[_selectedWeekIdx].week}_${currentDay.dayKey}_${_selectedProfileKey}_${_nextIdSeq++}',
      ),
    );
    if (result == null || !mounted) {
      return;
    }
    setState(() {
      if (editIndex != null) {
        list[editIndex] = result;
      } else {
        list.add(result);
      }
      _isDirty = true;
    });
  }

  void _moveExercise(int index, int delta) {
    final currentDay = _weeks[_selectedWeekIdx].days[_selectedDayIdx];
    final list = currentDay.profiles[_selectedProfileKey];
    if (list == null) {
      return;
    }
    final nextIdx = index + delta;
    if (nextIdx < 0 || nextIdx >= list.length) {
      return;
    }
    setState(() {
      final item = list.removeAt(index);
      list.insert(nextIdx, item);
      _isDirty = true;
    });
  }

  void _deleteExercise(int index) {
    final currentDay = _weeks[_selectedWeekIdx].days[_selectedDayIdx];
    final list = currentDay.profiles[_selectedProfileKey];
    if (list == null) {
      return;
    }
    setState(() {
      list.removeAt(index);
      _isDirty = true;
    });
  }

  Future<void> _openJsonDialog() async {
    final currentJson = const JsonEncoder.withIndent('  ')
        .convert(_buildProgramData().toJson());
    final imported = await showDialog<ProgramData>(
      context: context,
      builder: (_) => ProgramJsonDialog(initialJson: currentJson),
    );
    if (imported != null && mounted) {
      setState(() {
        _loadFromProgram(imported);
        _isDirty = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Loaded program JSON into editor')),
      );
    }
  }

  Future<bool> _confirmDiscardChanges() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              Navigator.of(dialogContext).maybePop(false),
        },
        child: Focus(
          autofocus: true,
          child: AlertDialog(
            title: const Text('Discard unsaved program changes?'),
            content: const Text(
              'You have unsaved edits to this program. Leave without saving?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Keep Editing'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Discard'),
              ),
            ],
          ),
        ),
      ),
    );
    return discard ?? false;
  }

  Future<void> _save() async {
    if (_isSaving) {
      return;
    }
    final program = _buildProgramData();
    if (program.programName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Program name cannot be empty')),
      );
      return;
    }
    setState(() => _isSaving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    await widget.controller.saveProgram(program);
    if (mounted) {
      _isDirty = false;
      messenger.showSnackBar(
        SnackBar(
          content: Text(widget.controller.statusMessage ?? 'Program saved'),
        ),
      );
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentWeek = _weeks[_selectedWeekIdx];
    final currentDay = currentWeek.days[_selectedDayIdx];
    final exercises = currentDay.profiles[_selectedProfileKey] ?? const [];

    return PopScope(
      canPop: !_isDirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || !_isDirty) {
          return;
        }
        final navigator = Navigator.of(context);
        final shouldDiscard = await _confirmDiscardChanges();
        if (shouldDiscard && mounted) {
          setState(() => _isDirty = false);
          navigator.pop();
        }
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              Navigator.of(context).maybePop(),
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Edit Program'),
              actions: [
                IconButton(
                  tooltip: 'Import / Export JSON',
                  icon: const Icon(Icons.code),
                  onPressed: _openJsonDialog,
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: FilledButton.icon(
                    onPressed: _isSaving ? null : _save,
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
                        TextField(
                          controller: _nameController,
                          onChanged: (_) => _markDirty(),
                          decoration: const InputDecoration(
                            labelText: 'Program Name',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Training Profiles',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (final p in _profiles)
                              InputChip(
                                label: Text(p.label),
                                onDeleted: _profiles.length > 1
                                    ? () => _deleteProfile(p)
                                    : null,
                              ),
                            ActionChip(
                              avatar: const Icon(Icons.add, size: 16),
                              label: const Text('Add Profile'),
                              onPressed: _addProfile,
                            ),
                          ],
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
                          'Week',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (var i = 0; i < _weeks.length; i++)
                              ChoiceChip(
                                label: Text('W${_weeks[i].week}'),
                                selected: _selectedWeekIdx == i,
                                onSelected: (selected) {
                                  if (selected) {
                                    setState(() {
                                      _selectedWeekIdx = i;
                                      _selectedDayIdx = 0;
                                    });
                                  }
                                },
                              ),
                            ActionChip(
                              avatar: const Icon(Icons.copy, size: 16),
                              label: const Text('Duplicate Week'),
                              onPressed: _duplicateWeek,
                            ),
                            if (_weeks.length > 1)
                              ActionChip(
                                avatar: const Icon(
                                  Icons.delete_outline,
                                  size: 16,
                                ),
                                label: const Text('Delete Week'),
                                onPressed: _deleteCurrentWeek,
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Day',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (var i = 0; i < currentWeek.days.length; i++)
                              ChoiceChip(
                                label: Text(currentWeek.days[i].label),
                                selected: _selectedDayIdx == i,
                                onSelected: (selected) {
                                  if (selected) {
                                    setState(() => _selectedDayIdx = i);
                                  }
                                },
                              ),
                            ActionChip(
                              avatar: const Icon(Icons.add, size: 16),
                              label: const Text('Add Day'),
                              onPressed: _addDay,
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Editing Profile Exercises',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final p in _profiles)
                              ChoiceChip(
                                label: Text(p.label),
                                selected: _selectedProfileKey == p.key,
                                onSelected: (selected) {
                                  if (selected) {
                                    setState(() => _selectedProfileKey = p.key);
                                  }
                                },
                              ),
                          ],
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
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Exercises (${exercises.length})',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 10),
                        if (exercises.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              'No exercises yet for this day/profile.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        for (var i = 0; i < exercises.length; i++)
                          ProgramExerciseTile(
                            exercise: exercises[i],
                            canMoveUp: i > 0,
                            canMoveDown: i < exercises.length - 1,
                            onMoveUp: () => _moveExercise(i, -1),
                            onMoveDown: () => _moveExercise(i, 1),
                            onEdit: () => _addOrEditExercise(editIndex: i),
                            onDelete: () => _deleteExercise(i),
                          ),
                        OutlinedButton.icon(
                          onPressed: () => _addOrEditExercise(),
                          icon: const Icon(Icons.add),
                          label: const Text('Add Exercise'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
