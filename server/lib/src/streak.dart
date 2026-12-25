/// The streak rules. Pure functions: no clock, network or database.
///
/// - A week runs Monday to Sunday in each person's own time zone.
/// - Each person has their own goal: a number of different days to train.
/// - A week is won only when both people reach their own goal.
/// - Late logging is allowed for [graceHours] after a person's week ends.
/// - A missed week resets the streak. An open week never does.
library;

import 'package:timezone/timezone.dart' as tz;

const graceHours = 24;

/// One workout: when it started, and when it was saved in Hevy.
class Training {
  const Training(this.start, [this.created]);

  final DateTime start;
  final DateTime? created;
}

/// A weekly goal that applies from [week] until a later one replaces it.
class Goal {
  const Goal(this.week, this.days);

  /// A Monday, as a UTC midnight.
  final DateTime week;
  final int days;
}

class Person {
  const Person({
    required this.location,
    required this.goals,
    required this.trainings,
  });

  final tz.Location location;
  final List<Goal> goals;
  final List<Training> trainings;

  DateTime currentWeek(DateTime now) => weekOf(now, location);

  int? goalFor(DateTime week) {
    Goal? latest;
    for (final goal in goals) {
      if (goal.week.isAfter(week)) continue;
      if (latest == null || goal.week.isAfter(latest.week)) latest = goal;
    }
    return latest?.days;
  }

  /// The moment from which nothing logged can count towards [week].
  DateTime deadline(DateTime week) => tz.TZDateTime(
    location,
    week.year,
    week.month,
    week.day + 7,
    graceHours,
  ).toUtc();

  PersonWeek week(DateTime week) {
    final closes = deadline(week);
    final days = List.filled(7, false);
    for (final training in trainings) {
      final created = training.created;
      if (created != null && !created.isBefore(closes)) continue;
      final day = localDay(training.start, location);
      final index = day.difference(week).inDays;
      if (!day.isBefore(week) && index < 7) days[index] = true;
    }
    return PersonWeek(goal: goalFor(week), days: days);
  }
}

class PersonWeek {
  const PersonWeek({required this.goal, required this.days});

  final int? goal;

  /// Monday to Sunday: whether they trained that day.
  final List<bool> days;

  int get daysTrained => days.where((trained) => trained).length;
  bool get complete => goal != null && daysTrained >= goal!;
}

enum WeekStatus { won, missed, open }

class PairWeek {
  const PairWeek(this.week, this.a, this.b, this.status);

  final DateTime week;
  final PersonWeek a;
  final PersonWeek b;
  final WeekStatus status;
}

class Streak {
  const Streak({
    required this.current,
    required this.best,
    required this.weeks,
  });

  final int current;
  final int best;

  /// Oldest first.
  final List<PairWeek> weeks;
}

/// The local calendar day of [moment], as a UTC midnight so that days can be
/// compared and subtracted without daylight-saving surprises.
DateTime localDay(DateTime moment, tz.Location location) {
  final local = tz.TZDateTime.from(moment, location);
  return DateTime.utc(local.year, local.month, local.day);
}

/// The Monday of the week that [moment] falls in.
DateTime weekOf(DateTime moment, tz.Location location) {
  final day = localDay(moment, location);
  return DateTime.utc(day.year, day.month, day.day - (day.weekday - 1));
}

Streak streakFor({
  required DateTime firstWeek,
  required Person a,
  required Person b,
  required DateTime now,
}) {
  final weekA = a.currentWeek(now);
  final weekB = b.currentWeek(now);
  final lastWeek = weekA.isAfter(weekB) ? weekA : weekB;

  final weeks = <PairWeek>[];
  var current = 0;
  var best = 0;
  for (
    var week = firstWeek;
    !week.isAfter(lastWeek);
    week = week.add(const Duration(days: 7))
  ) {
    final forA = a.week(week);
    final forB = b.week(week);
    final closed =
        !now.isBefore(a.deadline(week)) && !now.isBefore(b.deadline(week));
    final WeekStatus status;
    if (forA.complete && forB.complete) {
      status = WeekStatus.won;
      current++;
      if (current > best) best = current;
    } else if (closed) {
      status = WeekStatus.missed;
      current = 0;
    } else {
      status = WeekStatus.open;
    }
    weeks.add(PairWeek(week, forA, forB, status));
  }
  return Streak(current: current, best: best, weeks: weeks);
}
