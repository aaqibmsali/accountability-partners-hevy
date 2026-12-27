/// The made-up story that the widget checks on both phones go through: alex and
/// sam have kept a streak for four weeks, and this week is still open.
library;

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:spotters_server/fake_hevy.dart';

final _server = Uri.parse('http://localhost:8080');

class Story {
  Story._(this._earlier, this._hevy, this._hevyServer, this._database);

  /// Starts the stand-in for Hevy. The app's server must be running already.
  static Future<Story> start() async {
    final env = Platform.environment;
    final hevy = FakeHevy(
      clientId: env['HEVY_CLIENT_ID']!,
      clientSecret: env['HEVY_CLIENT_SECRET']!,
    )..webhook = _server.resolve('/webhook/hevy');
    // Two days of this week other than today, so today can still be logged.
    final now = DateTime.now().toUtc();
    final earlier = [
      for (var day = 1; day <= 3; day++)
        if (day != now.weekday) now.add(Duration(days: day - now.weekday)),
    ];
    hevy
      ..addPerson('alex')
      ..addPerson('sam')
      ..addPerson('jo')
      ..addPerson('max')
      ..logWorkout('alex', earlier[0])
      ..logWorkout('alex', earlier[1])
      ..logWorkout('sam', earlier[1]);
    return Story._(
      earlier,
      hevy,
      await io.serve(hevy.handler, InternetAddress.loopbackIPv4, 9090),
      await Connection.openFromUrl(env['DATABASE_URL']!),
    );
  }

  final List<DateTime> _earlier;
  final FakeHevy _hevy;
  final HttpServer _hevyServer;
  final Connection _database;

  Future<void> close() async {
    await _database.close();
    await _hevyServer.close(force: true);
  }

  /// Sam accepts the invite that alex just made, with a goal of 2 days.
  Future<void> samJoins() async {
    final invites = await _database.execute('select code from invites');
    await _joinAs('sam', invites.single.first! as String, goal: 2);
    // Four earlier weeks, as if they had been partners for longer.
    await _database.execute(
      "update pairs set created_at = now() - interval '28 days'",
    );
    await _database.execute(
      'insert into goals select user_id, week - 35, days from goals',
    );
    await _database.execute(
      "insert into workouts select id, 'earlier-' || n, "
      "date_trunc('week', now()) - n * interval '1 day' + interval '12 hours' "
      'from users, generate_series(1, 28) n where n % 7 in (1, 3, 5)',
    );
  }

  /// Jo and max become partners too, and alex is back to 3 days a week.
  Future<void> twoMoreJoin() async {
    await _database.execute(
      "update goals set days = 3 where user_id = 'id-alex'",
    );
    for (final day in _earlier.take(2)) {
      _hevy.logWorkout('alex', day);
    }
    // Jo has three days with today. On a weekend a fourth could be too late, and
    // then jo's streak would be over or about to end.
    final weekend = DateTime.now().toUtc().weekday > DateTime.friday;
    for (final (name, goal, weeks) in [
      ('jo', weekend ? 3 : 4, 2),
      ('max', 1, 0),
    ]) {
      await _database.execute(
        "insert into invites values ('invite-for-$name', 'id-alex', "
        "now() + interval '1 day')",
      );
      await _joinAs(name, 'invite-for-$name', goal: goal);
      await _database.execute(
        "update pairs set created_at = now() - interval '${7 * weeks} days' "
        "where 'id-$name' in (user_a, user_b)",
      );
      await _database.execute(
        "insert into goals values ('id-$name', "
        "date_trunc('week', now())::date - 35, $goal)",
      );
      await _database.execute(
        "insert into workouts select 'id-$name', 'earlier-' || n, "
        "date_trunc('week', now()) - n * interval '1 day' "
        "+ interval '12 hours' from generate_series(1, 28) n where n % 7 < 4",
      );
    }
    _hevy
      ..logWorkout('jo', _earlier[0])
      ..logWorkout('jo', _earlier[1]);
    await _train('jo');
    await _train('max');
    await _hevy.announce('alex', _hevy.people['alex']!.workouts.last);
  }

  Future<void> samTrains() => _train('sam');

  Future<void> alexTrains() => _train('alex');

  /// Changes this week to one where alex needs every day left, starting today.
  Future<void> alexIsLate() async {
    final workouts = _hevy.people['alex']!.workouts;
    for (final workout in workouts) {
      workout
        ..deleted = true
        ..updated = DateTime.now().toUtc();
    }
    await _database.execute(
      Sql.named(
        "update goals set days = @days where user_id = 'id-alex' "
        "and week = date_trunc('week', now())::date",
      ),
      parameters: {'days': 8 - DateTime.now().toUtc().weekday},
    );
    await _hevy.announce('alex', workouts.last);
  }

  Future<void> _train(String username) =>
      _hevy.announce(username, _hevy.logWorkout(username, DateTime.now()));

  /// The partner uses the website.
  Future<void> _joinAs(
    String username,
    String invite, {
    required int goal,
  }) async {
    final client = http.Client();
    final cookies = <String, String>{};
    Future<http.Response> send(String method, Uri uri, [Object? body]) async {
      final request = http.Request(method, uri)
        ..followRedirects = false
        ..headers['x-app'] = '1'
        ..headers['cookie'] = cookies.entries
            .map((cookie) => '${cookie.key}=${cookie.value}')
            .join('; ');
      if (body != null) request.body = jsonEncode(body);
      final response = await http.Response.fromStream(
        await client.send(request),
      );
      if (response.statusCode >= 400) throw '$uri: ${response.body}';
      for (final cookie
          in response.headersSplitValues['set-cookie'] ?? const <String>[]) {
        final parsed = Cookie.fromSetCookieValue(cookie);
        cookies[parsed.name] = parsed.value;
      }
      return response;
    }

    final login = await send('GET', _server.resolve('/auth/login'));
    final state = Uri.parse(
      login.headers['location']!,
    ).queryParameters['state']!;
    await send(
      'GET',
      _server.replace(
        path: '/auth/callback',
        queryParameters: {'state': state, 'code': _hevy.codeFor(username)},
      ),
    );
    await send('PUT', _server.resolve('/api/goal'), {'days': goal});
    await send('POST', _server.resolve('/api/invites/$invite/accept'));
    client.close();
  }
}
