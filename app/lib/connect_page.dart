import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// What people see before they sign in.
class ConnectPage extends StatelessWidget {
  const ConnectPage({
    super.key,
    required this.onConnect,
    this.inviteFrom,
    this.problem,
  });

  final VoidCallback onConnect;
  final String? inviteFrom;
  final String? problem;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final from = inviteFrom;
    return Scaffold(
      body: PageBody(
        children: [
          const SizedBox(height: 48),
          Text(
            from == null
                ? 'Keep a gym streak together'
                : '$from wants to keep a gym streak with you',
            style: display.copyWith(fontSize: 52),
          ),
          const SizedBox(height: 20),
          Text(
            'You each pick how many days a week you\'ll train. When you both '
            'hit your own goal, the streak goes up by a week. If one of you '
            'misses, it starts again.',
            style: text.bodyLarge,
          ),
          const SizedBox(height: 32),
          if (problem case final problem?) ...[
            Text(problem, style: const TextStyle(color: partnerColor)),
            const SizedBox(height: 16),
          ],
          FilledButton(
            onPressed: onConnect,
            child: const Text('Connect with Hevy'),
          ),
          const SizedBox(height: 16),
          Text(
            'We only read when you trained, and never change anything in Hevy. '
            'Your partner sees your training days, not your exercises or '
            'weights.',
            style: text.bodySmall,
          ),
        ],
      ),
    );
  }
}
