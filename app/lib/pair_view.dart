import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'barbell.dart';
import 'theme.dart';

/// This week with one partner.
class PairSummary extends StatelessWidget {
  const PairSummary({super.key, required this.pair, required this.today});

  final Pair pair;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final week = pair.thisWeek;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Barbell(streak: pair.streak, me: week.me, partner: week.partner),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: PersonDays(name: 'You', week: week.me, color: myColor),
            ),
            Expanded(
              child: PersonDays(
                name: pair.partner,
                week: week.partner,
                color: partnerColor,
                alignEnd: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(weekMessage(pair, today)),
      ],
    );
  }
}

/// One or two sentences on what has to happen next.
String weekMessage(Pair pair, DateTime today) {
  final name = pair.partner;
  if (pair.partnerNeedsReconnect) {
    return '$name needs to connect to Hevy again before their workouts count.';
  }

  final past = pair.pastWeeks.firstOrNull;
  if (past != null &&
      past.status == WeekStatus.open &&
      today.weekday == DateTime.monday) {
    final who = switch ((past.me.complete, past.partner.complete)) {
      (true, _) => '$name is short',
      (_, true) => 'You are short',
      _ => 'You are both short',
    };
    return '$who for last week. A workout you forgot to log still counts '
        'if you add it to Hevy today.';
  }

  final week = pair.thisWeek;
  String days(int count) => '$count more ${count == 1 ? 'day' : 'days'}';
  return switch ((week.me.complete, week.partner.complete)) {
    (true, true) => 'You both made it. This week counts.',
    (true, false) =>
      'You\'re done. $name needs ${days(week.partner.remaining)} by Sunday.',
    (false, true) =>
      '$name is done. You need ${days(week.me.remaining)} by Sunday.',
    (false, false) =>
      'By Sunday, you need ${days(week.me.remaining)} '
          'and $name needs ${days(week.partner.remaining)}.',
  };
}

/// The streak with one partner, with earlier weeks.
class PairPage extends StatelessWidget {
  const PairPage({
    super.key,
    required this.pair,
    required this.today,
    required this.onEnd,
  });

  final Pair pair;
  final DateTime today;
  final Future<void> Function() onEnd;

  Future<void> _confirmEnd(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Stop training with ${pair.partner}?'),
        content: const Text(
          'The streak and its history are deleted for both of you.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep the streak'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: partnerColor),
            child: const Text('Stop and delete'),
          ),
        ],
      ),
    );
    if (sure ?? false) await onEnd();
  }

  @override
  Widget build(BuildContext context) {
    final past = pair.pastWeeks.toList();
    return Scaffold(
      appBar: AppBar(
        backgroundColor: chalk,
        title: Text(
          'You and ${pair.partner}',
          style: display.copyWith(fontSize: 28),
        ),
      ),
      body: PageBody(
        children: [
          Panel(
            child: PairSummary(pair: pair, today: today),
          ),
          const SizedBox(height: 16),
          Text('Earlier weeks', style: display.copyWith(fontSize: 26)),
          const SizedBox(height: 4),
          if (past.isEmpty)
            const Text('This is your first week together.')
          else ...[
            Text(
              'Best streak: ${pair.best} ${pair.best == 1 ? 'week' : 'weeks'}',
            ),
            const SizedBox(height: 12),
            for (final week in past) _PastWeek(week: week, name: pair.partner),
          ],
          const SizedBox(height: 32),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => _confirmEnd(context),
              style: TextButton.styleFrom(foregroundColor: partnerColor),
              child: Text('Stop training with ${pair.partner}'),
            ),
          ),
        ],
      ),
    );
  }
}

class _PastWeek extends StatelessWidget {
  const _PastWeek({required this.week, required this.name});

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  final PairWeek week;
  final String name;

  @override
  Widget build(BuildContext context) {
    String count(PersonWeek person) =>
        '${person.trained} of ${person.goal ?? 0}';
    final (label, icon) = switch (week.status) {
      WeekStatus.won => ('Counted', Icons.check),
      WeekStatus.missed => ('Missed', Icons.close),
      WeekStatus.open => ('Still open', Icons.schedule),
    };
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: steel, width: 0.5)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: Text(
              '${week.monday.day} ${_months[week.monday.month - 1]}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            child: Text(
              'You ${count(week.me)}, $name ${count(week.partner)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            icon,
            size: 18,
            color: week.status == WeekStatus.missed ? partnerColor : ink,
          ),
          const SizedBox(width: 4),
          Text(label),
        ],
      ),
    );
  }
}
