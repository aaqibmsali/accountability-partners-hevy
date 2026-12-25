/// What the home screen widgets show. Worked out here, so that both phones
/// always agree. Pure functions: no clock, network or database.
library;

import 'streak.dart';

/// Where one person's week stands.
enum Progress { onTrack, atRisk, hit, missed }

/// Where a shared streak stands, in the order that the widgets list them.
enum PairState { expiring, yourTurn, open, theirTurn, kept, ended }

/// One person's current week, on [today] in their own time zone.
class WidgetWeek {
  WidgetWeek(this.week, this.today);

  factory WidgetWeek.of(Person person, DateTime now) => WidgetWeek(
    person.week(person.currentWeek(now)),
    localDay(now, person.location),
  );

  final PersonWeek week;
  final DateTime today;

  int get needed {
    final left = (week.goal ?? 0) - week.daysTrained;
    return left < 0 ? 0 : left;
  }

  Progress get progress {
    if (week.goal == null) return Progress.onTrack;
    final index = today.weekday - 1;
    final daysLeft = 7 - index - (week.days[index] ? 1 : 0);
    if (needed == 0) return Progress.hit;
    if (needed > daysLeft) return Progress.missed;
    return needed == daysLeft ? Progress.atRisk : Progress.onTrack;
  }
}

/// One line of the widget's list of streaks.
class WidgetPair {
  const WidgetPair({
    required this.id,
    required this.partner,
    required this.state,
    required this.status,
    required this.weeks,
  });

  final int id;
  final String partner;
  final PairState state;

  /// The line under the partner's name.
  final String status;
  final int weeks;

  Map<String, dynamic> toJson() => {
    'id': id,
    'partner': partner,
    'state': state.name,
    'status': status,
    'streak': weeks,
  };
}

WidgetPair widgetPair({
  required int id,
  required String partner,
  required bool partnerNeedsReconnect,
  required WidgetWeek me,
  required WidgetWeek them,
  required Streak streak,
}) {
  WidgetPair pair(PairState state, String status) => WidgetPair(
    id: id,
    partner: partner,
    state: state,
    status: status,
    // The app still has the old number until the week is over.
    weeks: state == PairState.ended ? 0 : streak.current,
  );

  // Their workouts are deleted until they connect again.
  if (partnerNeedsReconnect) {
    return pair(PairState.ended, 'They have to reconnect Hevy');
  }

  // Last week can still be saved on Monday, by logging a forgotten workout.
  final monday = me.today.subtract(Duration(days: me.today.weekday - 1));
  final last = streak.weeks
      .where((w) => w.week.isBefore(monday) && w.status == WeekStatus.open)
      .lastOrNull;
  if (last != null && streak.current > 0) {
    return pair(
      PairState.expiring,
      last.a.complete
          ? 'They can still log last week'
          : 'Log last week\'s workouts today',
    );
  }

  final mine = me.progress;
  final theirs = them.progress;
  if (mine == Progress.missed || theirs == Progress.missed) {
    return pair(PairState.ended, 'Start again on Monday');
  }
  if (them.week.goal == null) {
    return pair(PairState.open, 'They have no goal yet');
  }
  if (mine == Progress.atRisk) {
    return pair(PairState.expiring, 'You have no rest days left');
  }
  if (theirs == Progress.atRisk) {
    return pair(PairState.expiring, 'No rest days left');
  }
  if (theirs == Progress.hit) {
    return mine == Progress.hit
        ? pair(PairState.kept, 'Both done this week')
        : pair(PairState.yourTurn, 'They\'re done. Your turn');
  }
  return mine == Progress.hit
      ? pair(PairState.theirTurn, 'Needs ${_days(them.needed, more: true)}')
      : pair(
          PairState.open,
          'They need ${_days(them.needed)}, you need ${me.needed}',
        );
}

/// Everything the widgets draw.
Map<String, dynamic> widgetFeed({
  required String username,
  required WidgetWeek me,
  required Person person,
  required List<WidgetPair> pairs,
}) {
  final today = me.today;
  final monday = today.subtract(Duration(days: today.weekday - 1));
  final trained = {
    for (final training in person.trainings)
      localDay(training.start, person.location),
  };
  final days = [
    for (final day in trained)
      if (day.year == today.year && day.month == today.month) day.day,
  ]..sort();
  final sorted = [...pairs]
    ..sort((a, b) {
      if (a.state != b.state) return a.state.index - b.state.index;
      if (a.weeks != b.weeks) return b.weeks - a.weeks;
      return a.partner.compareTo(b.partner);
    });
  return {
    'username': username,
    'goal': me.week.goal,
    'days': me.week.days,
    // Monday is 0.
    'today': today.weekday - 1,
    'dates': [for (var i = 0; i < 7; i++) monday.add(Duration(days: i)).day],
    'headline': headline(me, pairs.where((p) => p.weeks > 0).length),
    'month': {
      'name': _months[today.month - 1],
      'firstDay': DateTime.utc(today.year, today.month).weekday - 1,
      'length': DateTime.utc(today.year, today.month + 1, 0).day,
      'today': today.day,
      'trained': days,
    },
    'pairs': [for (final pair in sorted) pair.toJson()],
  };
}

/// What this person has to do, when [streaks] of their streaks are going.
String headline(WidgetWeek me, int streaks) {
  if (me.week.goal == null) return 'Set your goal in the app';
  return switch (me.progress) {
    Progress.hit => 'You\'ve done your part',
    Progress.missed => 'Start again on Monday',
    _ =>
      '${_days(me.needed, more: true)} to '
          '${switch (streaks) {
            0 => 'go',
            1 => 'keep 1 streak',
            _ => 'keep $streaks streaks',
          }}',
  };
}

String _days(int count, {bool more = false}) =>
    '$count ${more ? 'more ' : ''}${count == 1 ? 'day' : 'days'}';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
