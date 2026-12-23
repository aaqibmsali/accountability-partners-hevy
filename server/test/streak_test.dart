import 'package:spotters_server/src/streak.dart';
import 'package:test/test.dart';
import 'package:timezone/data/latest_all.dart';
import 'package:timezone/timezone.dart' as tz;

final week1 = DateTime.utc(2026, 11, 30); // a Monday
final week2 = DateTime.utc(2026, 12, 7);
final week3 = DateTime.utc(2026, 12, 14);

/// Noon UTC on the given days of a week (0 is Monday), saved an hour later.
List<Training> on(DateTime week, List<int> days) => [
  for (final day in days)
    Training(
      week.add(Duration(days: day, hours: 12)),
      week.add(Duration(days: day, hours: 13)),
    ),
];

Person person(
  int goal,
  List<Training> trainings, {
  String zone = 'UTC',
  List<Goal>? goals,
}) => Person(
  location: tz.getLocation(zone),
  goals: goals ?? [Goal(week1, goal)],
  trainings: trainings,
);

Streak run(Person a, Person b, DateTime now) =>
    streakFor(firstWeek: week1, a: a, b: b, now: now);

void main() {
  setUpAll(initializeTimeZones);

  test('counts a week when each person reaches their own goal', () {
    final a = person(3, on(week1, [0, 2, 4]));
    final b = person(1, on(week1, [5]));
    final streak = run(a, b, week2.add(const Duration(days: 2)));
    expect(streak.weeks.first.status, WeekStatus.won);
    expect(streak.current, 1);
  });

  test('does not count a week when only one person reaches their goal', () {
    final a = person(3, on(week1, [0, 1, 2, 3, 4]));
    final b = person(2, on(week1, [5]));
    final streak = run(a, b, week2.add(const Duration(days: 2)));
    expect(streak.weeks.first.status, WeekStatus.missed);
    expect(streak.current, 0);
  });

  test('two workouts on one day count as one day', () {
    final a = person(2, on(week1, [0, 0]));
    final b = person(1, on(week1, [0]));
    expect(
      run(a, b, week2.add(const Duration(days: 2))).weeks.first.a.daysTrained,
      1,
    );
    expect(run(a, b, week2.add(const Duration(days: 2))).current, 0);
  });

  test('goes up as soon as the second person finishes', () {
    final a = person(1, on(week1, [0]));
    final now = week1.add(const Duration(days: 1, hours: 20));
    expect(run(a, person(1, []), now).current, 0);
    expect(run(a, person(1, on(week1, [1])), now).current, 1);
  });

  test('an unfinished week does not break the streak', () {
    final a = person(1, on(week1, [0]));
    final streak = run(a, a, week2.add(const Duration(days: 3)));
    expect(streak.weeks.last.status, WeekStatus.open);
    expect(streak.current, 1);
  });

  test('a missed week resets the streak but keeps the best', () {
    final a = person(1, [
      ...on(week1, [0]),
      ...on(week2, [0]),
    ]);
    final streak = run(a, a, week3.add(const Duration(days: 9)));
    expect(streak.current, 0);
    expect(streak.best, 2);
  });

  test('last week stays open for a day so late logs count', () {
    final sunday = week1.add(const Duration(days: 6, hours: 18));
    final justInTime = Training(
      sunday,
      week2.add(const Duration(hours: 23, minutes: 59)),
    );
    final tooLate = Training(sunday, week2.add(const Duration(hours: 24)));
    final done = person(1, on(week1, [0]));

    expect(
      run(
        done,
        person(1, []),
        week2.add(const Duration(hours: 23)),
      ).weeks.first.status,
      WeekStatus.open,
    );
    final later = week2.add(const Duration(days: 3));
    expect(run(done, person(1, [justInTime]), later).current, 1);
    expect(run(done, person(1, [tooLate]), later).current, 0);
  });

  test('days follow each person\'s own time zone', () {
    // 02:00 UTC on Monday is still Sunday evening in New York.
    final training = [Training(week2.add(const Duration(hours: 2)))];
    final newYork = person(1, training, zone: 'America/New_York');
    final london = person(1, training, zone: 'Europe/London');
    expect(newYork.week(week1).days.last, isTrue);
    expect(london.week(week1).daysTrained, 0);
    expect(london.week(week2).days.first, isTrue);
  });

  test('a week waits for the partner whose Sunday ends later', () {
    final auckland = person(1, on(week1, [0]), zone: 'Pacific/Auckland');
    final losAngeles = person(1, [], zone: 'America/Los_Angeles');
    // Closed in Auckland (Mon 24:00 local), still open in Los Angeles.
    final now = week2.add(const Duration(hours: 20));
    expect(run(auckland, losAngeles, now).weeks.first.status, WeekStatus.open);
  });

  test('daylight saving changes do not shift days', () {
    // The clocks go back in London on Sunday 25 October 2026.
    final monday = DateTime.utc(2026, 10, 19);
    final p = person(
      1,
      [Training(DateTime.utc(2026, 10, 25, 23, 30))],
      zone: 'Europe/London',
      goals: [Goal(monday, 1)],
    );
    expect(p.week(monday).days, [
      false,
      false,
      false,
      false,
      false,
      false,
      true,
    ]);
    expect(p.deadline(monday), DateTime.utc(2026, 10, 27));
  });

  test('a new goal does not rewrite earlier weeks', () {
    final a = person(
      0,
      [
        ...on(week1, [0]),
        ...on(week2, [0]),
      ],
      goals: [Goal(week1, 1), Goal(week2, 2)],
    );
    final b = person(1, [
      ...on(week1, [0]),
      ...on(week2, [0]),
    ]);
    final streak = run(a, b, week3.add(const Duration(days: 2)));
    expect(streak.weeks[0].status, WeekStatus.won);
    expect(streak.weeks[1].status, WeekStatus.missed);
  });

  test('a week with no goal set cannot be won', () {
    final a = person(0, on(week1, [0, 1, 2]), goals: []);
    final b = person(1, on(week1, [0]));
    expect(run(a, b, week1.add(const Duration(days: 4))).current, 0);
  });
}
