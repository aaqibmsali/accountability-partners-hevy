import 'dart:convert';

import 'package:http/http.dart' as http;

/// A message from the server that can be shown as it is.
class ApiError implements Exception {
  ApiError(this.status, this.message);

  final int status;
  final String message;

  bool get signedOut => status == 401;
}

class PersonWeek {
  PersonWeek.fromJson(Map<String, dynamic> json)
    : goal = json['goal'] as int?,
      days = (json['days'] as List).cast<bool>();

  final int? goal;

  /// Monday to Sunday: whether they trained that day.
  final List<bool> days;

  int get trained => days.where((day) => day).length;
  int get remaining => ((goal ?? 0) - trained).clamp(0, 7);
  bool get complete => goal != null && remaining == 0;
}

enum WeekStatus { won, missed, open }

class PairWeek {
  PairWeek.fromJson(Map<String, dynamic> json)
    : monday = DateTime.parse('${json['monday']}T00:00:00Z'),
      status = WeekStatus.values.byName(json['status'] as String),
      me = PersonWeek.fromJson(json['me'] as Map<String, dynamic>),
      partner = PersonWeek.fromJson(json['partner'] as Map<String, dynamic>);

  final DateTime monday;
  final WeekStatus status;
  final PersonWeek me;
  final PersonWeek partner;
}

class Pair {
  Pair.fromJson(Map<String, dynamic> json, DateTime thisMonday)
    : id = json['id'] as int,
      partner = json['partner'] as String,
      partnerNeedsReconnect = json['partnerNeedsReconnect'] as bool,
      streak = json['streak'] as int,
      best = json['best'] as int,
      weeks = [
        for (final week in json['weeks'] as List)
          PairWeek.fromJson(week as Map<String, dynamic>),
      ],
      _thisMonday = thisMonday;

  final int id;
  final String partner;
  final bool partnerNeedsReconnect;
  final int streak;
  final int best;

  /// Oldest first. A partner far east of here can already be a week ahead.
  final List<PairWeek> weeks;
  final DateTime _thisMonday;

  PairWeek get thisWeek => weeks.lastWhere(
    (week) => !week.monday.isAfter(_thisMonday),
    orElse: () => weeks.last,
  );

  Iterable<PairWeek> get pastWeeks =>
      weeks.reversed.where((week) => week.monday.isBefore(thisWeek.monday));
}

class Home {
  Home.fromJson(Map<String, dynamic> json)
    : this._(json, DateTime.parse('${json['today']}T00:00:00Z'));

  Home._(Map<String, dynamic> json, this.today)
    : username = json['username'] as String,
      needsReconnect = json['needsReconnect'] as bool,
      upToDate = json['upToDate'] as bool,
      thisWeek = PersonWeek.fromJson(json['thisWeek'] as Map<String, dynamic>),
      nextGoal = json['nextGoal'] as int?,
      pairs = [
        for (final pair in json['pairs'] as List)
          Pair.fromJson(
            pair as Map<String, dynamic>,
            today.subtract(Duration(days: today.weekday - 1)),
          ),
      ];

  final DateTime today;
  final String username;
  final bool needsReconnect;
  final bool upToDate;
  final PersonWeek thisWeek;
  final int? nextGoal;
  final List<Pair> pairs;
}

class Api {
  Api(this._client, this._origin);

  final http.Client _client;
  final Uri _origin;

  /// Only on phones. In a browser a cookie does this.
  String? token;

  /// Swaps the code from a sign-in link for a session token.
  Future<String> startSession(String code, String verifier) async =>
      (await _send('POST', '/api/app-session', {
            'code': code,
            'verifier': verifier,
          }))['token']
          as String;

  Future<Home> home() async => Home.fromJson(await _send('GET', '/api/home'));

  Future<void> setTimeZone(String name) =>
      _send('PUT', '/api/time-zone', {'timeZone': name});

  Future<void> setGoal(int days) => _send('PUT', '/api/goal', {'days': days});

  Future<String> createInvite() async =>
      (await _send('POST', '/api/invites'))['url'] as String;

  Future<String> inviteFrom(String code) async =>
      (await _send('GET', '/api/invites/$code'))['from'] as String;

  Future<void> acceptInvite(String code) =>
      _send('POST', '/api/invites/$code/accept');

  Future<void> endPair(int id) => _send('DELETE', '/api/pairs/$id');

  Future<void> signOut() => _send('POST', '/api/sign-out');

  Future<void> deleteAccount() => _send('DELETE', '/api/account');

  Future<Map<String, dynamic>> _send(
    String method,
    String path, [
    Object? body,
  ]) async {
    final request = http.Request(method, _origin.resolve(path))
      ..headers['x-app'] = '1';
    if (token != null) request.headers['authorization'] = 'Bearer $token';
    if (body != null) request.body = jsonEncode(body);
    try {
      final response = await http.Response.fromStream(
        await _client.send(request),
      );
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) return json;
      throw ApiError(response.statusCode, json['error'] as String);
    } on http.ClientException {
      throw ApiError(0, 'You seem to be offline. Check your connection.');
    } on FormatException {
      throw ApiError(0, 'The server is not answering. Try again in a minute.');
    }
  }
}
