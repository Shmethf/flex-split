import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/workout_models.dart';
import '../state/tracker_controller.dart';

class SettingsDialog extends StatefulWidget {
  const SettingsDialog({super.key, required this.controller});

  final TrackerController controller;

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  late final TextEditingController _urlController;
  late final TextEditingController _tokenController;
  bool _obscureToken = true;
  bool _testing = false;
  ConnectionTestResult? _testResult;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(
      text: widget.controller.settings.apiBaseUrl,
    );
    _tokenController = TextEditingController(
      text: widget.controller.settings.authToken,
    );
  }

  @override
  void dispose() {
    _urlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  ServerSettings _currentCandidate() {
    return ServerSettings(
      apiBaseUrl: _urlController.text.trim(),
      authToken: _tokenController.text.trim(),
    );
  }

  Future<void> _handleTest() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final result = await widget.controller.testConnection(_currentCandidate());
    if (mounted) {
      setState(() {
        _testResult = result;
        _testing = false;
      });
    }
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
          title: const Text('Server Settings'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _urlController,
                  decoration: const InputDecoration(
                    labelText: 'API Base URL',
                    hintText: 'http://127.0.0.1:8765/api',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _tokenController,
                  obscureText: _obscureToken,
                  decoration: InputDecoration(
                    labelText: 'Bearer Token (optional)',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureToken ? Icons.visibility : Icons.visibility_off,
                      ),
                      onPressed: () {
                        setState(() => _obscureToken = !_obscureToken);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: _testing ? null : _handleTest,
                      icon: const Icon(Icons.network_check),
                      label: Text(_testing ? 'Testing...' : 'Test Connection'),
                    ),
                  ],
                ),
                if (_testResult != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _testResult!.message,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: _testResult!.authenticated
                          ? const Color(0xFF34D399)
                          : (_testResult!.reachable
                                ? const Color(0xFFFBBF24)
                                : const Color(0xFFF87171)),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final navigator = Navigator.of(context);
                await widget.controller.updateSettings(_currentCandidate());
                navigator.pop();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
