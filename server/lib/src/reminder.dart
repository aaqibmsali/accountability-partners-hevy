import 'streak.dart';

/// The one line under a streak on the home screen widget.
class Reminder {
  const Reminder(this.text, {this.urgent = false});

  final String text;

  /// The person has to do something today, or the streak ends.
  final bool urgent;
}

/// What matters most right now to the first person of [streak].
///
/// [today] and [week] are that person's own day and Monday.
Reminder reminderFor({
  required Streak streak,
  required String partner,
  required bool partnerNeedsReconnect,
  required DateTime today,
  required DateTime week,
}) {
  String days(int count) => '$count more ${count == 1 ? 'day' : 'days'}';

  final last = streak.weeks
      .where((w) => w.week.isBefore(week) && w.status == WeekStatus.open)
      .lastOrNull;
  if (last != null && !last.a.complete && today.weekday == DateTime.monday) {
    return const Reminder('Forgot to log last week? Do it today', urgent: true);
  }
  if (partnerNeedsReconnect) {
    return Reminder('$partner has to reconnect Hevy');
  }

  final now = streak.weeks.lastWhere((w) => !w.week.isAfter(week));
  final (me, them) = (now.a, now.b);
  if (me.goal == null) return const Reminder('Set your goal in the app');
  if (me.complete) {
    if (them.complete) return const Reminder('You both made it this week');
    final goal = them.goal;
    return Reminder(
      goal == null
          ? '$partner has no goal yet'
          : 'You\'re done. $partner needs ${days(goal - them.daysTrained)}',
    );
  }

  final needed = me.goal! - me.daysTrained;
  final trainedToday = me.days[today.weekday - 1];
  final daysLeft = 7 - today.weekday + (trainedToday ? 0 : 1);
  if (needed > daysLeft) return const Reminder('Too few days left this week');
  if (needed == daysLeft && !trainedToday) {
    return Reminder(
      streak.current > 0
          ? 'Train today to keep the streak'
          : 'Train today to start a streak',
      urgent: true,
    );
  }
  return Reminder('Train ${days(needed)} by Sunday');
}
