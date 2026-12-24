import 'package:spotters_server/src/streak.dart';
import 'package:spotters_server/src/widget.dart';
import 'package:test/test.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

final monday = DateTime.utc(2026, 12, 14);

PersonWeek days(int? goal, List<int> trained) => PersonWeek(
  goal: goal,
  days: [for (var i = 0; i < 7; i++) trained.contains(i)],
);

/// Someone's week on the given day, where Monday is 0.
WidgetWeek week(int? goal, List<int> trained, {required int day}) =>
    WidgetWeek(days(goal, trained), monday.add(Duration(days: day)));

WidgetPair pairOf(
  WidgetWeek me,
  WidgetWeek them, {
  int streak = 4,
  bool reconnect = false,
  PairWeek? lastWeek,
}) => widgetPair(
  id: 1,
  partner: 'sam',
  partnerNeedsReconnect: reconnect,
  me: me,
  them: them,
  streak: Streak(
    current: streak,
    best: streak,
    weeks: [?lastWeek, PairWeek(monday, me.week, them.week, WeekStatus.open)],
  ),
);

void main() {
  test('one week goes from on track to at risk to missed', () {
    expect(week(3, [0], day: 2).progress, Progress.onTrack);
    expect(week(3, [0], day: 5).progress, Progress.atRisk);
    expect(week(3, [0], day: 6).progress, Progress.missed);
    expect(week(3, [0, 5], day: 5).progress, Progress.atRisk);
    expect(week(3, [0, 2, 4], day: 4).progress, Progress.hit);
    expect(week(2, [0, 2, 4], day: 6).progress, Progress.hit);
  });

  test('says where a shared streak stands', () {
    void check(WidgetWeek me, WidgetWeek them, PairState state, String text) {
      final pair = pairOf(me, them);
      expect((pair.state, pair.status), (state, text));
    }

    check(
      week(3, [0], day: 2),
      week(2, [0], day: 2),
      PairState.open,
      'They need 1 day, you need 2',
    );
    check(
      week(3, [0], day: 2),
      week(1, [0], day: 2),
      PairState.yourTurn,
      'They\'re done. Your turn',
    );
    check(
      week(1, [0], day: 2),
      week(3, [0], day: 2),
      PairState.theirTurn,
      'Needs 2 more days',
    );
    check(
      week(1, [0], day: 2),
      week(1, [0], day: 2),
      PairState.kept,
      'Both done this week',
    );
    check(
      week(3, [0], day: 5),
      week(1, [0], day: 5),
      PairState.expiring,
      'You have no rest days left',
    );
    check(
      week(1, [0], day: 5),
      week(3, [0], day: 5),
      PairState.expiring,
      'No rest days left',
    );
    check(
      week(1, [0], day: 6),
      week(3, [0], day: 6),
      PairState.ended,
      'Start again on Monday',
    );
  });

  test('uses each person\'s own day', () {
    // It is already Sunday for the partner, so their goal is out of reach.
    expect(
      pairOf(week(3, [0], day: 5), week(3, [0], day: 6)).state,
      PairState.ended,
    );
  });

  test('keeps an unfinished last week alive while it can be logged', () {
    PairWeek last(List<int> mine) => PairWeek(
      monday.subtract(const Duration(days: 7)),
      days(3, mine),
      days(2, [0]),
      WeekStatus.open,
    );
    WidgetPair onMonday(List<int> mine, {int streak = 4}) => pairOf(
      week(3, [], day: 0),
      week(2, [], day: 0),
      streak: streak,
      lastWeek: last(mine),
    );
    expect(onMonday([0]).state, PairState.expiring);
    expect(onMonday([0]).status, 'Log last week\'s workouts today');
    expect(onMonday([0, 1, 2]).status, 'They can still log last week');
    expect(onMonday([0], streak: 0).state, PairState.open);
  });

  test('handles missing goals and a lost connection', () {
    expect(
      pairOf(week(1, [0], day: 1), week(null, [], day: 1)).status,
      'They have no goal yet',
    );
    expect(
      pairOf(week(1, [0], day: 1), week(2, [], day: 1), reconnect: true).status,
      'They have to reconnect Hevy',
    );
    expect(headline(week(null, [], day: 1), 1), 'Set your goal in the app');
  });

  test('the headline counts the streaks at stake', () {
    expect(headline(week(3, [0], day: 2), 0), '2 more days to go');
    expect(headline(week(3, [0, 1], day: 2), 1), '1 more day to keep 1 streak');
    expect(headline(week(3, [0], day: 2), 2), '2 more days to keep 2 streaks');
    expect(headline(week(1, [0], day: 2), 2), 'You\'ve done your part');
    expect(headline(week(3, [], day: 6), 2), 'Start again on Monday');
  });

  test('lists what needs you first, and marks the month', () {
    tz.initializeTimeZones();
    WidgetPair pair(String name, PairState state, int weeks) => WidgetPair(
      id: 1,
      partner: name,
      state: state,
      status: '',
      weeks: weeks,
    );
    final feed = widgetFeed(
      username: 'alex',
      me: week(3, [0], day: 2),
      person: Person(
        location: tz.getLocation('Asia/Kolkata'),
        goals: const [],
        trainings: [
          // Already the 14th in India.
          Training(DateTime.utc(2026, 12, 13, 20)),
          Training(DateTime.utc(2026, 12, 3, 8)),
          Training(DateTime.utc(2026, 12, 3, 12)),
          Training(DateTime.utc(2026, 11, 30, 8)),
        ],
      ),
      pairs: [
        pair('ended', PairState.ended, 9),
        pair('b', PairState.open, 2),
        pair('a', PairState.open, 2),
        pair('long', PairState.open, 5),
        pair('urgent', PairState.expiring, 0),
      ],
    );
    expect(
      [for (final pair in feed['pairs'] as List) (pair as Map)['partner']],
      ['urgent', 'long', 'a', 'b', 'ended'],
    );
    expect(feed['today'], 2);
    expect(feed['dates'], [14, 15, 16, 17, 18, 19, 20]);
    expect(feed['month'], {
      'name': 'December',
      'firstDay': 1,
      'length': 31,
      'today': 16,
      'trained': [3, 14],
    });
  });
}
