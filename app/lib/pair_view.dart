import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'barbell.dart';
import 'theme.dart';
import 'week_table.dart';

/// This week with one partner, as a card that opens [PairPage].
class PairCard extends StatelessWidget {
  const PairCard({
    super.key,
    required this.pair,
    required this.today,
    required this.onTap,
  });

  final Pair pair;
  final DateTime today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: surface,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
              child: Row(
                children: [
                  _Avatar(name: pair.partner),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          pair.partner,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sectionTitle,
                        ),
                        Row(
                          children: [
                            const Icon(
                              Icons.local_fire_department,
                              size: 18,
                              color: flame,
                            ),
                            const SizedBox(width: 4),
                            Expanded(child: Text('${pair.streak} week streak')),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: muted),
                ],
              ),
            ),
            WeekTable(
              monday: pair.thisWeek.monday,
              today: today,
              rows: [
                ('You', pair.thisWeek.me),
                (pair.partner, pair.thisWeek.partner),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
              child: Text(weekMessage(pair, today)),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The first letter of a name, like Hevy shows for people with no photo.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.name});

  static const _colors = [
    Color(0xFFEF6C00),
    Color(0xFF00897B),
    Color(0xFF7B4DDB),
    Color(0xFFC2185B),
  ];

  final String name;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CircleAvatar(
      radius: 18,
      backgroundColor:
          _colors[name.codeUnits.fold(0, (sum, unit) => sum + unit) %
              _colors.length],
      child: Text(
        name.characters.first,
        style: const TextStyle(fontSize: 18, color: Colors.white),
      ),
    ),
  );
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
    final sure = await confirmDelete(
      context,
      title: 'Stop training with ${pair.partner}?',
      text: 'The streak and its history are deleted for both of you.',
      delete: 'Stop and delete',
      keep: 'Keep the streak',
    );
    if (sure) await onEnd();
  }

  @override
  Widget build(BuildContext context) {
    final past = pair.pastWeeks.toList();
    final week = pair.thisWeek;
    return Scaffold(
      appBar: AppBar(title: Text('You and ${pair.partner}')),
      body: PageBody(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: navy,
              border: Border.all(color: const Color(0xFF16213A)),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                Barbell(
                  streak: pair.streak,
                  me: week.me,
                  partner: week.partner,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _Side(name: 'You', week: week.me),
                    ),
                    Expanded(
                      child: _Side(
                        name: pair.partner,
                        week: week.partner,
                        end: true,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(weekMessage(pair, today)),
          const SizedBox(height: 28),
          Row(
            children: [
              const Expanded(child: Text('Earlier weeks', style: sectionTitle)),
              if (past.isNotEmpty)
                Text(
                  'Best: ${pair.best} ${pair.best == 1 ? 'week' : 'weeks'}',
                  style: label.copyWith(fontSize: 15),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (past.isEmpty)
            const Text(
              'This is your first week together.',
              style: TextStyle(color: muted),
            )
          else ...[
            _HistoryRow(
              cells: ['WEEK OF', 'YOU', pair.partner.toUpperCase()],
              style: label,
            ),
            for (final (i, week) in past.indexed)
              _HistoryRow(
                cells: [
                  _shortDate(week.monday),
                  _count(week.me),
                  _count(week.partner),
                ],
                status: week.status,
                shaded: i.isEven,
              ),
          ],
          const SizedBox(height: 28),
          TextButton(
            onPressed: () => _confirmEnd(context),
            style: TextButton.styleFrom(foregroundColor: danger),
            child: Text('Stop training with ${pair.partner}'),
          ),
        ],
      ),
    );
  }

  String _count(PersonWeek person) =>
      '${person.trained} of ${person.goal ?? 0}';

  String _shortDate(DateTime day) {
    const months = [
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
    return '${months[day.month - 1]} ${day.day}';
  }
}

/// A label with its value below, as Hevy shows workout stats.
class _Side extends StatelessWidget {
  const _Side({required this.name, required this.week, this.end = false});

  final String name;
  final PersonWeek week;
  final bool end;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
    children: [
      Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
      Text(
        week.goal == null
            ? 'No goal yet'
            : '${week.trained} of ${week.goal} '
                  '${week.goal == 1 ? 'day' : 'days'}',
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: end ? Colors.white : blue,
        ),
      ),
    ],
  );
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({
    required this.cells,
    this.style,
    this.status,
    this.shaded = false,
  });

  final List<String> cells;
  final TextStyle? style;
  final WeekStatus? status;
  final bool shaded;

  @override
  Widget build(BuildContext context) => Container(
    color: status == WeekStatus.won
        ? doneRow
        : shaded
        ? surface
        : null,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
    child: Row(
      children: [
        for (final cell in cells)
          Expanded(
            child: Text(
              cell,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        SizedBox(
          width: 24,
          child: switch (status) {
            WeekStatus.won => const Icon(
              Icons.check,
              size: 20,
              color: doneCheck,
              semanticLabel: 'Counted',
            ),
            WeekStatus.missed => const Icon(
              Icons.close,
              size: 20,
              color: danger,
              semanticLabel: 'Missed',
            ),
            WeekStatus.open => const Icon(
              Icons.schedule,
              size: 20,
              color: muted,
              semanticLabel: 'Still open',
            ),
            null => null,
          },
        ),
      ],
    ),
  );
}
