import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'theme.dart';

const _dayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// One week, a row per person. Trained days are blue circles, as in Hevy's
/// calendar, and a row turns green once that person has reached their goal.
class WeekTable extends StatelessWidget {
  const WeekTable({
    super.key,
    required this.monday,
    required this.today,
    required this.rows,
  });

  final DateTime monday;
  final DateTime today;
  final List<(String name, PersonWeek week)> rows;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ExcludeSemantics(
        child: _Row(
          name: const SizedBox(),
          days: [
            for (final day in _dayNames)
              Text(day[0], style: label.copyWith(fontSize: 12)),
          ],
          end: const Icon(Icons.check, size: 16, color: muted),
        ),
      ),
      for (final (name, week) in rows)
        Semantics(
          label: _spoken(name, week),
          excludeSemantics: true,
          child: _Row(
            color: week.complete ? doneRow : null,
            name: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  week.goal == null
                      ? 'No goal'
                      : '${week.trained} of ${week.goal}',
                  maxLines: 1,
                  style: label,
                ),
              ],
            ),
            days: [
              for (var i = 0; i < 7; i++)
                _Day(
                  date: monday.add(Duration(days: i)),
                  today: today,
                  trained: week.days[i],
                ),
            ],
            end: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: week.complete ? doneCheck : raised,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(
                Icons.check,
                size: 16,
                color: week.complete ? Colors.white : muted,
              ),
            ),
          ),
        ),
    ],
  );

  String _spoken(String name, PersonWeek week) {
    final trained = [
      for (final (i, day) in _dayNames.indexed)
        if (week.days[i]) day,
    ];
    final days = trained.isEmpty ? 'no training days' : trained.join(', ');
    return '$name, ${week.trained} of ${week.goal ?? 0}: $days';
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.name,
    required this.days,
    required this.end,
    this.color,
  });

  final Widget name;
  final List<Widget> days;
  final Widget end;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    color: color,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
    child: Row(
      children: [
        Expanded(flex: 3, child: name),
        Expanded(
          flex: 8,
          child: MediaQuery.withNoTextScaling(
            child: Row(
              children: [
                for (final day in days) Expanded(child: Center(child: day)),
              ],
            ),
          ),
        ),
        SizedBox(
          width: 32,
          child: Align(alignment: .centerRight, child: end),
        ),
      ],
    ),
  );
}

class _Day extends StatelessWidget {
  const _Day({required this.date, required this.today, required this.trained});

  final DateTime date;
  final DateTime today;
  final bool trained;

  @override
  Widget build(BuildContext context) => FittedBox(
    child: Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: trained ? blue : null,
        shape: BoxShape.circle,
      ),
      child: Text(
        '${date.day}',
        style: TextStyle(
          fontSize: 13,
          height: 1,
          fontWeight: trained ? FontWeight.w600 : FontWeight.w400,
          color: trained
              ? Colors.white
              : date == today
              ? blue
              : muted,
        ),
      ),
    ),
  );
}
