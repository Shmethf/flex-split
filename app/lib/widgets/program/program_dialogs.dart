import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/workout_models.dart';

class ProgramNameDialog extends StatefulWidget {
  const ProgramNameDialog({
    super.key,
    required this.title,
    required this.labelText,
    required this.confirmLabel,
  });

  final String title;
  final String labelText;
  final String confirmLabel;

  @override
  State<ProgramNameDialog> createState() => _ProgramNameDialogState();
}

class _ProgramNameDialogState extends State<ProgramNameDialog> {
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

class ExerciseSpecDialog extends StatefulWidget {
  const ExerciseSpecDialog({
    super.key,
    this.initial,
    required this.generatedId,
  });

  final ExerciseSpec? initial;
  final String generatedId;

  @override
  State<ExerciseSpecDialog> createState() => _ExerciseSpecDialogState();
}

class _ExerciseSpecDialogState extends State<ExerciseSpecDialog> {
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

class ProgramJsonDialog extends StatefulWidget {
  const ProgramJsonDialog({super.key, required this.initialJson});

  final String initialJson;

  @override
  State<ProgramJsonDialog> createState() => _ProgramJsonDialogState();
}

class _ProgramJsonDialogState extends State<ProgramJsonDialog> {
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
