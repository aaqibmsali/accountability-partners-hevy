import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// What people see before they sign in.
class ConnectPage extends StatelessWidget {
  const ConnectPage({
    super.key,
    required this.onConnect,
    required this.onPrivacy,
    this.inviteFrom,
    this.problem,
  });

  final VoidCallback onConnect;
  final VoidCallback onPrivacy;
  final String? inviteFrom;
  final String? problem;

  @override
  Widget build(BuildContext context) {
    final from = inviteFrom;
    return Scaffold(
      body: PageBody(
        children: [
          const Text('Gym Partners', style: pageTitle),
          const SizedBox(height: 72),
          Text(
            from == null
                ? 'Keep a gym streak together'
                : '$from wants to keep a gym streak with you',
            style: const TextStyle(
              fontSize: 34,
              height: 1.15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'You each pick how many days a week you\'ll train. When you both '
            'hit your own goal, the streak goes up by a week. If one of you '
            'misses, it starts again.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 28),
          if (problem case final problem?) ...[
            Text(problem, style: const TextStyle(color: danger)),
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
            style: label.copyWith(fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 12),
          Text(
            'For people aged 16 or over. This is an independent companion app, '
            'not made or endorsed by Hevy.',
            style: label.copyWith(fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: onPrivacy,
              child: const Text('How we handle your data'),
            ),
          ),
        ],
      ),
    );
  }
}
