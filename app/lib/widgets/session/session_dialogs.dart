import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class SessionAddExerciseDialog extends StatefulWidget {
  const SessionAddExerciseDialog({super.key});

  @override
  State<SessionAddExerciseDialog> createState() =>
      _SessionAddExerciseDialogState();
}

class _SessionAddExerciseDialogState extends State<SessionAddExerciseDialog> {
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

class SessionSwapExerciseDialog extends StatefulWidget {
  const SessionSwapExerciseDialog({
    super.key,
    required this.initialName,
    required this.options,
  });

  final String initialName;
  final List<String> options;

  @override
  State<SessionSwapExerciseDialog> createState() =>
      _SessionSwapExerciseDialogState();
}

class _SessionSwapExerciseDialogState extends State<SessionSwapExerciseDialog> {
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
