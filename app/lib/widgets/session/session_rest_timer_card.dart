import 'package:material_ui/material_ui.dart';

class SessionRestTimerCard extends StatelessWidget {
  const SessionRestTimerCard({
    super.key,
    required this.secondsLeft,
    required this.completed,
    required this.formattedDuration,
    required this.onStart,
    required this.onAddSeconds,
    required this.onStop,
  });

  final int secondsLeft;
  final bool completed;
  final String formattedDuration;
  final ValueChanged<int> onStart;
  final ValueChanged<int> onAddSeconds;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final active = secondsLeft > 0;
    final done = completed && !active;
    return Card(
      color: active
          ? const Color(0xFF0C2A47)
          : (done ? const Color(0xFF064E3B) : null),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(
              done ? Icons.check_circle_outline : Icons.timer_outlined,
              size: 20,
              color: done ? const Color(0xFF34D399) : null,
            ),
            Text(
              active ? formattedDuration : (done ? 'Rest Done!' : 'Rest Timer'),
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: active
                    ? const Color(0xFF38BDF8)
                    : (done ? const Color(0xFF34D399) : null),
              ),
            ),
            ActionChip(label: const Text('90s'), onPressed: () => onStart(90)),
            ActionChip(label: const Text('2m'), onPressed: () => onStart(120)),
            ActionChip(label: const Text('3m'), onPressed: () => onStart(180)),
            if (active) ...[
              ActionChip(
                label: const Text('+30s'),
                onPressed: () => onAddSeconds(30),
              ),
              ActionChip(label: const Text('Stop'), onPressed: onStop),
            ],
            if (done)
              ActionChip(label: const Text('Dismiss'), onPressed: onStop),
          ],
        ),
      ),
    );
  }
}
