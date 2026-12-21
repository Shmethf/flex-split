import 'package:material_ui/material_ui.dart';

import 'state/tracker_controller.dart';
import 'theme/app_theme.dart';
import 'widgets/settings_dialog.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = TrackerController();
  controller.initialize();
  runApp(FlexSplitApp(controller: controller));
}

class FlexSplitApp extends StatelessWidget {
  const FlexSplitApp({super.key, required this.controller});

  final TrackerController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FlexSplit',
      theme: AppTheme.dark(),
      debugShowCheckedModeBanner: false,
      home: _HomeShell(controller: controller),
    );
  }
}

class _HomeShell extends StatefulWidget {
  const _HomeShell({required this.controller});

  final TrackerController controller;

  @override
  State<_HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<_HomeShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final pending = ctrl.pendingSyncKeys.length;
        return Scaffold(
          appBar: AppBar(
            title: const Text('FlexSplit'),
            actions: [
              IconButton(
                tooltip: 'Sync with server',
                onPressed: ctrl.isSyncing ? null : ctrl.syncWithServer,
                icon: Badge(
                  isLabelVisible: pending > 0,
                  label: Text('$pending'),
                  child: ctrl.isSyncing
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync),
                ),
              ),
              IconButton(
                tooltip: 'Server settings',
                icon: const Icon(Icons.settings),
                onPressed: () {
                  showDialog<void>(
                    context: context,
                    builder: (_) => SettingsDialog(controller: ctrl),
                  );
                },
              ),
            ],
          ),
          body: Column(
            children: [
              _StatusBanner(controller: ctrl),
              Expanded(
                child: _selectedIndex == 0
                    ? _OverviewPlaceholder(
                        title: 'Schedule Grid',
                        subtitle: ctrl.program == null
                            ? 'Connect to your server or configure Settings to load your program.'
                            : '${ctrl.program!.programName}: ${ctrl.program!.weeks.length} weeks loaded, '
                                  '${ctrl.workoutLog.sessions.length} sessions logged.',
                      )
                    : _OverviewPlaceholder(
                        title: 'Progress Charts',
                        subtitle:
                            '${ctrl.workoutLog.sessions.length} sessions cached locally for progression tracking.',
                      ),
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (idx) {
              setState(() => _selectedIndex = idx);
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.grid_view_outlined),
                selectedIcon: Icon(Icons.grid_view),
                label: 'Schedule',
              ),
              NavigationDestination(
                icon: Icon(Icons.show_chart_outlined),
                selectedIcon: Icon(Icons.show_chart),
                label: 'Progress',
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.controller});

  final TrackerController controller;

  @override
  Widget build(BuildContext context) {
    final color = controller.isOnline
        ? const Color(0xFF064E3B)
        : const Color(0xFF451A03);
    final icon = controller.isOnline ? Icons.cloud_done : Icons.cloud_off;
    final message = controller.statusMessage ?? 'Ready';

    return Container(
      width: double.infinity,
      color: color,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

class _OverviewPlaceholder extends StatelessWidget {
  const _OverviewPlaceholder({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
