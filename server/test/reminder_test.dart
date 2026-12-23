import 'package:spotters_server/src/reminder.dart';
import 'package:spotters_server/src/streak.dart';
import 'package:test/test.dart';

final monday = DateTime.utc(2026, 12, 14);

PersonWeek person(int? goal, List<int> trained) => PersonWeek(
  goal: goal,
  days: [for (var i = 0; i < 7; i++) trained.contains(i)],
);

Reminder remind(
  PersonWeek me,
  PersonWeek partner, {
  required int day,
  int streak = 4,
  bool reconnect = false,
  PairWeek? lastWeek,
}) => reminderFor(
  streak: Streak(
    current: streak,
    best: streak,
    weeks: [?lastWeek, PairWeek(monday, me, partner, WeekStatus.open)],
  ),
  partner: 'sam',
  partnerNeedsReconnect: reconnect,
  today: monday.add(Duration(days: day)),
  week: monday,
);

void main() {
  test('counts down calmly while there is time', () {
    final reminder = remind(person(3, [0]), person(2, []), day: 2);
    expect(reminder.text, 'Train 2 more days by Sunday');
    expect(reminder.urgent, isFalse);
  });

  test('is urgent when today can\'t be skipped', () {
    final reminder = remind(person(3, [0]), person(2, []), day: 5);
    expect(reminder.text, 'Train today to keep the streak');
    expect(reminder.urgent, isTrue);
    expect(
      remind(person(3, [0]), person(2, []), day: 5, streak: 0).text,
      'Train today to start a streak',
    );
  });

  test('is calm again once today is done', () {
    final reminder = remind(person(3, [0, 5]), person(2, []), day: 5);
    expect(reminder.text, 'Train 1 more day by Sunday');
    expect(reminder.urgent, isFalse);
  });

  test('says when the goal is out of reach', () {
    expect(
      remind(person(4, [0]), person(2, []), day: 6).text,
      'Too few days left this week',
    );
  });

  test('says who the streak is waiting for', () {
    expect(
      remind(person(1, [0]), person(2, [1]), day: 2).text,
      'You\'re done. sam needs 1 more day',
    );
    expect(
      remind(person(1, [0]), person(1, [1]), day: 2).text,
      'You both made it this week',
    );
  });

  test('offers the last chance to log last week, on Monday only', () {
    final lastWeek = PairWeek(
      monday.subtract(const Duration(days: 7)),
      person(3, [0, 1]),
      person(2, [0, 1]),
      WeekStatus.open,
    );
    final me = person(3, []);
    final onMonday = remind(me, person(2, []), day: 0, lastWeek: lastWeek);
    expect(onMonday.text, 'Forgot to log last week? Do it today');
    expect(onMonday.urgent, isTrue);
    expect(
      remind(me, person(2, []), day: 1, lastWeek: lastWeek).text,
      'Train 3 more days by Sunday',
    );
  });

  test('handles missing goals and a lost connection', () {
    expect(
      remind(person(null, []), person(2, []), day: 1).text,
      'Set your goal in the app',
    );
    expect(
      remind(person(1, [0]), person(null, []), day: 1).text,
      'sam has no goal yet',
    );
    expect(
      remind(person(1, [0]), person(2, []), day: 1, reconnect: true).text,
      'sam has to reconnect Hevy',
    );
  });
}
