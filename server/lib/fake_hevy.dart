/// A small stand-in for Hevy, with made-up people and workouts. The tests and
/// local development use it, so nobody needs real Hevy accounts to try the app.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

class FakeWorkout {
  FakeWorkout(this.id, this.start, this.created) : updated = created;

  final String id;
  DateTime start;
  final DateTime created;
  DateTime updated;
  bool deleted = false;
}

class FakePerson {
  FakePerson(this.id, this.username);

  final String id;
  final String username;
  final List<FakeWorkout> workouts = [];
}

class FakeHevy {
  FakeHevy({
    required this.clientId,
    required this.clientSecret,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final String clientId;
  final String clientSecret;
  final DateTime Function() _clock;

  final people = <String, FakePerson>{};

  /// Every request path, so tests can check how often Hevy is called.
  final calls = <String>[];
  bool down = false;

  /// Acts as if the app's own ID or secret is wrong.
  bool refuseClient = false;

  /// Where to announce new workouts, if anywhere.
  Uri? webhook;

  final _codes = <String, String>{};
  final _access = <String, String>{};
  final _refresh = <String, String>{};
  var _next = 0;

  DateTime get _now => _clock().toUtc();

  FakePerson addPerson(String username) =>
      people[username] = FakePerson('id-$username', username);

  FakeWorkout logWorkout(String username, DateTime start, {DateTime? saved}) {
    final workout = FakeWorkout('w${_next++}', start.toUtc(), saved ?? _now);
    people[username]!.workouts.add(workout);
    return workout;
  }

  Future<void> announce(String username, FakeWorkout workout) async {
    if (webhook == null) return;
    final body = jsonEncode({
      'type': 'workout.created',
      'workoutId': workout.id,
      'userId': people[username]!.id,
    });
    final digest = Hmac(
      sha256,
      utf8.encode(clientSecret),
    ).convert(utf8.encode(body));
    await http.post(
      webhook!,
      headers: {'hevy-signature': 'sha256=$digest'},
      body: body,
    );
  }

  String codeFor(String username) {
    final code = 'code-${_next++}';
    _codes[code] = username;
    return code;
  }

  /// Ends every access token early. Refresh tokens still work.
  void expireAccess() => _access.clear();

  /// As if everyone removed the app in their Hevy settings.
  /// Someone disconnects the app in Hevy.
  void revoke(String username) {
    _access.removeWhere((_, owner) => owner == username);
    _refresh.removeWhere((_, owner) => owner == username);
  }

  void revokeAll() {
    _access.clear();
    _refresh.clear();
  }

  Handler get handler {
    final router = Router()
      ..get('/', _controls)
      ..post('/log', _log)
      ..get('/oauth/authorize', _authorize)
      ..post('/api/token', _token)
      ..get(
        '/v1/user/info',
        _authed((_, person) {
          return _json({
            'data': {'id': person.id, 'name': person.username},
          });
        }),
      )
      ..get(
        '/v1/workouts',
        _authed((request, person) {
          final workouts = person.workouts.where((w) => !w.deleted).toList()
            ..sort((a, b) => b.start.compareTo(a.start));
          return _page(request, 'workouts', workouts.map(_workout).toList());
        }),
      )
      ..get(
        '/v1/workouts/events',
        _authed((request, person) {
          final since = DateTime.parse(request.url.queryParameters['since']!);
          final changed =
              person.workouts.where((w) => !w.updated.isBefore(since)).toList()
                ..sort((a, b) => b.updated.compareTo(a.updated));
          return _page(request, 'events', [
            for (final workout in changed)
              workout.deleted
                  ? {'type': 'deleted', 'id': workout.id}
                  : {'type': 'updated', 'workout': _workout(workout)},
          ]);
        }),
      );
    return (request) {
      calls.add('/${request.url.path}');
      if (down) return Response(503, body: 'down');
      return router.call(request);
    };
  }

  Response _authorize(Request request) {
    final query = request.url.queryParameters;
    final back = Uri.parse(query['redirect_uri']!);
    Uri answer(Map<String, String> result) =>
        back.replace(queryParameters: {...result, 'state': query['state']!});
    return _html('Pretend to be Hevy', [
      '<p>Who is signing in?</p>',
      for (final name in people.keys)
        '<p><a href="${_escape('${answer({'code': codeFor(name)})}')}">$name</a></p>',
      '<p><a href="${_escape('${answer({'error': 'access_denied'})}')}">'
          'Say no</a></p>',
    ]);
  }

  Future<Response> _token(Request request) async {
    final form = Uri.splitQueryString(await request.readAsString());
    if (refuseClient ||
        form['client_id'] != clientId ||
        form['client_secret'] != clientSecret) {
      return _json({'error': 'invalid_client'}, 401);
    }
    final fromCode = form['grant_type'] == 'authorization_code';
    // Codes and refresh tokens both work only once.
    final username = fromCode
        ? _codes.remove(form['code'])
        : _refresh.remove(form['refresh_token']);
    if (username == null) return _json({'error': 'invalid_grant'}, 400);
    final access = 'access-${_next++}';
    final refresh = 'refresh-${_next++}';
    _access[access] = username;
    _refresh[refresh] = username;
    return _json({
      'access_token': access,
      'refresh_token': refresh,
      'expires_in': 3600,
      if (fromCode) 'user_id': people[username]!.id,
      if (fromCode) 'username': username,
    });
  }

  Handler _authed(Response Function(Request, FakePerson) handler) => (request) {
    final header = request.headers['authorization'] ?? '';
    final username = _access[header.replaceFirst('Bearer ', '')];
    if (username == null) return _json({'error': 'unauthorized'}, 401);
    return handler(request, people[username]!);
  };

  Response _page(Request request, String name, List<Object> items) {
    final query = request.url.queryParameters;
    final page = int.parse(query['page']!);
    final size = int.parse(query['pageSize']!);
    return _json({
      'page': page,
      'page_count': (items.length / size).ceil(),
      name: items.skip((page - 1) * size).take(size).toList(),
    });
  }

  Map<String, dynamic> _workout(FakeWorkout workout) => {
    'id': workout.id,
    'title': 'Sample workout',
    'start_time': workout.start.toIso8601String(),
    'created_at': workout.created.toIso8601String(),
    'updated_at': workout.updated.toIso8601String(),
    'exercises': <Object>[],
  };

  // A page with buttons for logging workouts by hand.

  Response _controls(Request request) => _html('Fake Hevy', [
    for (final person in people.values)
      '<form method="post" action="/log">'
          '<b>${person.username}</b>, '
          '${person.workouts.where((w) => !w.deleted).length} workouts '
          '<input type="hidden" name="who" value="${person.username}">'
          '<select name="daysAgo">'
          '${[for (var i = 0; i < 7; i++) '<option value="$i">${i == 0 ? 'today' : '$i days ago'}</option>'].join()}'
          '</select> <button>Log a workout</button></form>',
  ]);

  Future<Response> _log(Request request) async {
    final form = Uri.splitQueryString(await request.readAsString());
    final who = form['who']!;
    final start = _now.subtract(Duration(days: int.parse(form['daysAgo']!)));
    await announce(who, logWorkout(who, start));
    return Response.seeOther('/');
  }

  Response _html(String title, List<String> body) => Response.ok(
    '<!doctype html><meta name="viewport" content="width=device-width">'
    '<title>$title</title><style>body{font:18px system-ui;margin:40px}'
    'form{margin:16px 0}</style><h1>$title</h1>${body.join()}',
    headers: {'content-type': 'text/html; charset=utf-8'},
  );

  String _escape(String text) => const HtmlEscape().convert(text);

  Response _json(Object body, [int status = 200]) => Response(
    status,
    body: jsonEncode(body),
    headers: {'content-type': 'application/json'},
  );
}
