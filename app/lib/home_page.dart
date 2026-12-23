import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'barbell.dart';
import 'goal_picker.dart';
import 'pair_view.dart';
import 'theme.dart';

enum _MenuItem { signOut, deleteAccount }

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.api,
    required this.home,
    required this.onRefresh,
    required this.onReconnect,
    required this.onSignedOut,
    this.inviteFrom,
    this.onAcceptInvite,
    this.onDismissInvite,
  });

  final Api api;
  final Home home;
  final Future<void> Function() onRefresh;
  final VoidCallback onReconnect;
  final VoidCallback onSignedOut;

  /// Who sent the invite that brought this person here, if any.
  final String? inviteFrom;
  final VoidCallback? onAcceptInvite;
  final VoidCallback? onDismissInvite;

  /// Runs [action] and shows the reason if it fails.
  Future<bool> _try(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
      return true;
    } on ApiError catch (error) {
      if (context.mounted) showMessage(context, error.message);
      return false;
    }
  }

  Future<void> _invite(BuildContext context) async {
    String? url;
    await _try(context, () async => url = await api.createInvite());
    if (url == null || !context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => _InviteDialog(url: url!),
    );
  }

  Future<void> _editGoal(BuildContext context) => showDialog<void>(
    context: context,
    builder: (dialog) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: GoalPicker(
            initial: home.nextGoal ?? home.thisWeek.goal ?? 3,
            note: home.pairs.isEmpty
                ? null
                : 'Your new goal starts on Monday. This week stays as it is.',
            onSave: (days) async {
              if (await _try(dialog, () => api.setGoal(days))) {
                if (dialog.mounted) Navigator.pop(dialog);
                await onRefresh();
              }
            },
          ),
        ),
      ),
    ),
  );

  Future<void> _menu(BuildContext context, _MenuItem item) async {
    if (item == _MenuItem.deleteAccount) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Delete your account?'),
          content: const Text(
            'Your goal, your streaks and everything we read from Hevy are '
            'deleted. Your workouts in Hevy stay as they are.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep my account'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              style: TextButton.styleFrom(foregroundColor: partnerColor),
              child: const Text('Delete account'),
            ),
          ],
        ),
      );
      if (!(sure ?? false) || !context.mounted) return;
    }
    final done = await _try(context, switch (item) {
      _MenuItem.signOut => api.signOut,
      _MenuItem.deleteAccount => api.deleteAccount,
    });
    if (done) onSignedOut();
  }

  void _openPair(BuildContext context, Pair pair) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (page) => PairPage(
          pair: pair,
          today: home.today,
          onEnd: () async {
            if (await _try(page, () => api.endPair(pair.id))) {
              if (page.mounted) Navigator.pop(page);
              await onRefresh();
            }
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final goal = home.thisWeek.goal!;
    final next = home.nextGoal;
    return Scaffold(
      body: PageBody(
        onRefresh: onRefresh,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Spotters', style: display.copyWith(fontSize: 32)),
              ),
              IconButton(
                onPressed: onRefresh,
                tooltip: 'Check for new workouts',
                icon: const Icon(Icons.refresh),
              ),
              PopupMenuButton<_MenuItem>(
                tooltip: 'Account',
                icon: const Icon(Icons.more_vert),
                onSelected: (item) => _menu(context, item),
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: _MenuItem.signOut,
                    child: Text('Sign out'),
                  ),
                  PopupMenuItem(
                    value: _MenuItem.deleteAccount,
                    child: Text('Delete account'),
                  ),
                ],
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Your goal is $goal ${goal == 1 ? 'day' : 'days'} a week'
                  '${next != null && next != goal ? ', then $next from Monday' : ''}.',
                ),
              ),
              TextButton(
                onPressed: () => _editGoal(context),
                child: const Text('Change goal'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (home.needsReconnect)
            _Notice(
              text:
                  'Hevy has stopped sharing your workouts, so new ones don\'t '
                  'count yet.',
              action: 'Connect again',
              onPressed: onReconnect,
            )
          else if (!home.upToDate)
            const _Notice(
              text:
                  'We couldn\'t reach Hevy just now, so the newest workouts '
                  'may be missing.',
            ),
          if (inviteFrom case final from?)
            _Notice(
              text: '$from wants to keep a streak with you.',
              action: 'Start the streak',
              onPressed: onAcceptInvite,
              onDismiss: onDismissInvite,
            ),
          for (final pair in home.pairs)
            Panel(
              onTap: () => _openPair(context, pair),
              child: PairSummary(pair: pair, today: home.today),
            ),
          if (home.pairs.isEmpty)
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Barbell(streak: 0, me: home.thisWeek),
                  const SizedBox(height: 16),
                  PersonDays(name: 'You', week: home.thisWeek, color: myColor),
                  const SizedBox(height: 16),
                  const Text(
                    'The other side is empty. Send someone a link, and your '
                    'streak starts this week.',
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () => _invite(context),
            child: Text(
              home.pairs.isEmpty
                  ? 'Invite a partner'
                  : 'Invite another partner',
            ),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.text,
    this.action,
    this.onPressed,
    this.onDismiss,
  });

  final String text;
  final String? action;
  final VoidCallback? onPressed;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text),
        if (action case final action?) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              FilledButton(onPressed: onPressed, child: Text(action)),
              if (onDismiss != null)
                TextButton(onPressed: onDismiss, child: const Text('Not now')),
            ],
          ),
        ],
      ],
    ),
  );
}

class _InviteDialog extends StatefulWidget {
  const _InviteDialog({required this.url});

  final String url;

  @override
  State<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<_InviteDialog> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.url));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Send this link to your partner'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(widget.url),
        const SizedBox(height: 12),
        Text(
          'It works for one person and expires in 7 days.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
      FilledButton(
        onPressed: _copy,
        child: Text(_copied ? 'Copied' : 'Copy link'),
      ),
    ],
  );
}
