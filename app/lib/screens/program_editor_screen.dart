import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/workout_models.dart';
import '../state/tracker_controller.dart';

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
      builder: (_) => const _SimpleNameDialog(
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
      builder: (_) => const _SimpleNameDialog(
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
      builder: (_) => _ExerciseSpecDialog(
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
      builder: (_) => _JsonImportExportDialog(initialJson: currentJson),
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
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0F172A),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0xFF334155),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        exercises[i].name,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                      Text(
                                        '${exercises[i].workingSets ?? 1} x ${exercises[i].targetReps ?? '-'}'
                                        '${exercises[i].mode != null ? '  |  ${exercises[i].mode}' : ''}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Move up',
                                  icon: const Icon(
                                    Icons.arrow_upward,
                                    size: 18,
                                  ),
                                  onPressed: i > 0
                                      ? () => _moveExercise(i, -1)
                                      : null,
                                ),
                                IconButton(
                                  tooltip: 'Move down',
                                  icon: const Icon(
                                    Icons.arrow_downward,
                                    size: 18,
                                  ),
                                  onPressed: i < exercises.length - 1
                                      ? () => _moveExercise(i, 1)
                                      : null,
                                ),
                                IconButton(
                                  tooltip: 'Edit exercise',
                                  icon: const Icon(Icons.edit, size: 18),
                                  onPressed: () =>
                                      _addOrEditExercise(editIndex: i),
                                ),
                                IconButton(
                                  tooltip: 'Delete exercise',
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                  ),
                                  onPressed: () => _deleteExercise(i),
                                ),
                              ],
                            ),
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

class _SimpleNameDialog extends StatefulWidget {
  const _SimpleNameDialog({
    required this.title,
    required this.labelText,
    required this.confirmLabel,
  });

  final String title;
  final String labelText;
  final String confirmLabel;

  @override
  State<_SimpleNameDialog> createState() => _SimpleNameDialogState();
}

class _SimpleNameDialogState extends State<_SimpleNameDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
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
          title: Text(widget.title),
          content: TextField(
            controller: _controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: widget.labelText,
              border: const OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop(_controller.text.trim()),
              child: Text(widget.confirmLabel),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExerciseSpecDialog extends StatefulWidget {
  const _ExerciseSpecDialog({this.initial, required this.generatedId});

  final ExerciseSpec? initial;
  final String generatedId;

  @override
  State<_ExerciseSpecDialog> createState() => _ExerciseSpecDialogState();
}

class _ExerciseSpecDialogState extends State<_ExerciseSpecDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _setsController;
  late final TextEditingController _repsController;
  late final TextEditingController _modeController;
  late final TextEditingController _rpeController;
  late final TextEditingController _restController;
  late final TextEditingController _sub1Controller;
  late final TextEditingController _sub2Controller;
  late final TextEditingController _notesController;

  @override
  void initState() {
    super.initState();
    final e = widget.initial;
    _nameController = TextEditingController(text: e?.name ?? '');
    _setsController = TextEditingController(
      text: (e?.workingSets ?? 2).toString(),
    );
    _repsController = TextEditingController(text: e?.targetReps ?? '8-12');
    _modeController = TextEditingController(text: e?.mode ?? '');
    _rpeController = TextEditingController(text: e?.targetRpe ?? '');
    _restController = TextEditingController(text: e?.rest ?? '');
    _sub1Controller = TextEditingController(text: e?.sub1 ?? '');
    _sub2Controller = TextEditingController(text: e?.sub2 ?? '');
    _notesController = TextEditingController(text: e?.notes ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _setsController.dispose();
    _repsController.dispose();
    _modeController.dispose();
    _rpeController.dispose();
    _restController.dispose();
    _sub1Controller.dispose();
    _sub2Controller.dispose();
    _notesController.dispose();
    super.dispose();
  }

  String? _nullIfEmpty(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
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
          title: Text(
            widget.initial == null ? 'Add Exercise' : 'Edit Exercise',
          ),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: _nameController,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Exercise Name',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _setsController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Working Sets',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _repsController,
                          decoration: const InputDecoration(
                            labelText: 'Target Reps',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _modeController,
                          decoration: const InputDecoration(
                            labelText: 'Mode / Tempo',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _rpeController,
                          decoration: const InputDecoration(
                            labelText: 'Target RPE',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _restController,
                    decoration: const InputDecoration(
                      labelText: 'Rest (e.g. 2 min)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _sub1Controller,
                    decoration: const InputDecoration(
                      labelText: 'Sub 1',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _sub2Controller,
                    decoration: const InputDecoration(
                      labelText: 'Sub 2',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _notesController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Notes / Cues',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
              ),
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
                if (name.isEmpty) {
                  return;
                }
                final spec = ExerciseSpec(
                  id: widget.initial?.id ?? widget.generatedId,
                  name: name,
                  warmupSets: widget.initial?.warmupSets,
                  workingSets: int.tryParse(_setsController.text.trim()),
                  targetReps: _nullIfEmpty(_repsController),
                  mode: _nullIfEmpty(_modeController),
                  targetRpe: _nullIfEmpty(_rpeController),
                  rest: _nullIfEmpty(_restController),
                  sub1: _nullIfEmpty(_sub1Controller),
                  sub2: _nullIfEmpty(_sub2Controller),
                  notes: _nullIfEmpty(_notesController),
                );
                Navigator.of(context).pop(spec);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}

class _JsonImportExportDialog extends StatefulWidget {
  const _JsonImportExportDialog({required this.initialJson});

  final String initialJson;

  @override
  State<_JsonImportExportDialog> createState() =>
      _JsonImportExportDialogState();
}

class _JsonImportExportDialogState extends State<_JsonImportExportDialog> {
  late final TextEditingController _jsonController;
  String? _error;

  @override
  void initState() {
    super.initState();
    _jsonController = TextEditingController(text: widget.initialJson);
  }

  @override
  void dispose() {
    _jsonController.dispose();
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
          title: const Text('Import / Export Program JSON'),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 280,
                  child: TextField(
                    controller: _jsonController,
                    maxLines: null,
                    expands: true,
                    style: const TextStyle(fontSize: 12),
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: const Color(0xFFF87171)),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: _jsonController.text));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Copied JSON to clipboard')),
                );
              },
              child: const Text('Copy JSON'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                try {
                  final decoded =
                      jsonDecode(_jsonController.text) as Map<String, dynamic>;
                  final program = ProgramData.fromJson(decoded);
                  if (program.programName.trim().isEmpty ||
                      program.availableProfiles.isEmpty ||
                      program.weeks.isEmpty) {
                    setState(
                      () => _error = 'JSON must include program_name, available_profiles, and weeks.',
                    );
                    return;
                  }
                  Navigator.of(context).pop(program);
                } catch (err) {
                  setState(() => _error = 'Invalid JSON: $err');
                }
              },
              child: const Text('Apply JSON'),
            ),
          ],
        ),
      ),
    );
  }
}
