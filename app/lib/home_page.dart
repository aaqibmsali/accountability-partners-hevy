import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'goal_picker.dart';
import 'pair_view.dart';
import 'theme.dart';
import 'week_table.dart';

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
    required this.onPrivacy,
    this.onGetPhoneApp,
    this.suggestWidget = false,
    this.onAddWidget,
  });

  final Api api;
  final Home home;
  final Future<void> Function() onRefresh;
  final VoidCallback onReconnect;
  final VoidCallback onSignedOut;
  final VoidCallback onPrivacy;

  /// Who sent the invite that brought this person here, if any.
  final String? inviteFrom;
  final VoidCallback? onAcceptInvite;
  final VoidCallback? onDismissInvite;

  /// Null in the phone app itself.
  final VoidCallback? onGetPhoneApp;

  /// Whether this is a phone without the widget.
  final bool suggestWidget;

  /// Null when the person has to add the widget by hand.
  final VoidCallback? onAddWidget;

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

  Future<void> invite(BuildContext context) async {
    String? url;
    await _try(context, () async => url = await api.createInvite());
    if (url == null || !context.mounted) return;
    await showSheet(
      context,
      title: 'Send this link to your partner',
      builder: (context) => _InviteLink(url: url!),
    );
  }

  Future<void> _editGoal(BuildContext context) => showSheet(
    context,
    title: 'How many days a week will you train?',
    builder: (sheet) => GoalPicker(
      initial: home.nextGoal ?? home.thisWeek.goal ?? 3,
      note: home.pairs.isEmpty
          ? null
          : 'Your new goal starts on Monday. This week stays as it is.',
      onSave: (days) async {
        if (await _try(context, () => api.setGoal(days))) {
          if (sheet.mounted) Navigator.pop(sheet);
          await onRefresh();
        }
      },
    ),
  );

  Future<void> _menu(BuildContext context) => showSheet(
    context,
    title: home.username,
    builder: (sheet) => Material(
      color: surface,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (onGetPhoneApp case final getPhoneApp?) ...[
            ListTile(
              leading: const Icon(Icons.phone_iphone),
              title: const Text('Get the home screen widget'),
              onTap: () {
                Navigator.pop(sheet);
                getPhoneApp();
              },
            ),
            const Divider(height: 1, color: line),
          ],
          ListTile(
            leading: const Icon(Icons.lock_outline),
            title: const Text('Privacy'),
            onTap: () {
              Navigator.pop(sheet);
              onPrivacy();
            },
          ),
          const Divider(height: 1, color: line),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Sign out'),
            onTap: () async {
              Navigator.pop(sheet);
              if (await _try(context, api.signOut)) onSignedOut();
            },
          ),
          const Divider(height: 1, color: line),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('Delete account'),
            iconColor: danger,
            textColor: danger,
            onTap: () async {
              Navigator.pop(sheet);
              await _deleteAccount(context);
            },
          ),
        ],
      ),
    ),
  );

  Future<void> _deleteAccount(BuildContext context) async {
    final sure = await confirmDelete(
      context,
      title: 'Delete your account?',
      text:
          'Your goal, your streaks and everything we read from Hevy are '
          'deleted. Your workouts in Hevy stay as they are.',
      delete: 'Delete account',
      keep: 'Keep my account',
    );
    if (!sure || !context.mounted) return;
    if (await _try(context, api.deleteAccount)) onSignedOut();
  }

  void openPair(BuildContext context, Pair pair) {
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
    final monday = home.today.subtract(Duration(days: home.today.weekday - 1));
    return Scaffold(
      body: PageBody(
        onRefresh: onRefresh,
        children: [
          Row(
            children: [
              const Expanded(child: Text('Gym Partners', style: pageTitle)),
              IconButton(
                onPressed: onRefresh,
                tooltip: 'Check for new workouts',
                icon: const Icon(Icons.refresh),
              ),
              IconButton(
                onPressed: () => _menu(context),
                tooltip: 'Account',
                icon: const Icon(Icons.settings_outlined),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Panel(
            onTap: () => _editGoal(context),
            child: Row(
              children: [
                const Text('Your goal'),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    '$goal ${goal == 1 ? 'day' : 'days'} a week'
                    '${next != null && next != goal ? ', $next from Monday' : ''}',
                    textAlign: TextAlign.end,
                    style: const TextStyle(color: muted),
                  ),
                ),
                const Icon(Icons.chevron_right, color: muted),
              ],
            ),
          ),
          if (home.needsReconnect)
            _Notice(
              text:
                  'Hevy has stopped sharing your workouts, so we deleted our '
                  'copy. Connect again within 7 days to get your streaks back.',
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
          if (home.pairs.isNotEmpty && suggestWidget)
            _Notice(
              text:
                  'See your streaks on your home screen, without opening the '
                  'app.'
                  '${onAddWidget == null ? ' Touch and hold the home screen, tap Edit, then Add Widget, and search for Gym Partners.' : ''}',
              action: onAddWidget == null ? null : 'Add the widget',
              onPressed: onAddWidget,
            ),
          const SizedBox(height: 4),
          if (home.pairs.isEmpty) ...[
            const Text('This week', style: sectionTitle),
            const SizedBox(height: 12),
            Material(
              color: surface,
              borderRadius: BorderRadius.circular(8),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: WeekTable(
                  monday: monday,
                  today: home.today,
                  rows: [('You', home.thisWeek)],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Send someone a link to train together. Your streak starts this '
              'week.',
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => invite(context),
              child: const Text('Invite a partner'),
            ),
          ] else ...[
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Partners', style: sectionTitle),
                TextButton.icon(
                  onPressed: () => invite(context),
                  icon: const Icon(Icons.add, size: 20),
                  label: const Text('Invite a partner'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            for (final pair in home.pairs)
              PairCard(
                pair: pair,
                today: home.today,
                onTap: () => openPair(context, pair),
              ),
          ],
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
          FilledButton(onPressed: onPressed, child: Text(action)),
          if (onDismiss != null) ...[
            const SizedBox(height: 10),
            GreyButton(text: 'Not now', onPressed: onDismiss),
          ],
        ],
      ],
    ),
  );
}

class _InviteLink extends StatefulWidget {
  const _InviteLink({required this.url});

  final String url;

  @override
  State<_InviteLink> createState() => _InviteLinkState();
}

class _InviteLinkState extends State<_InviteLink> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.url));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          border: Border.all(color: line),
          borderRadius: BorderRadius.circular(8),
        ),
        child: SelectableText(widget.url),
      ),
      const SizedBox(height: 12),
      Text(
        'It works for one person and expires in 7 days.',
        style: label.copyWith(fontSize: 14),
      ),
      const SizedBox(height: 20),
      FilledButton(
        onPressed: _copy,
        child: Text(_copied ? 'Copied' : 'Copy link'),
      ),
      const SizedBox(height: 4),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  );
}
