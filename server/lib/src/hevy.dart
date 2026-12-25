import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';

/// Hevy no longer accepts this person's sign-in. They have to connect again.
class HevySignInExpired implements Exception {}

/// Hevy could not be reached, or gave an answer we can't use. Worth retrying.
class HevyUnavailable implements Exception {
  HevyUnavailable(this.reason);

  final String reason;

  @override
  String toString() => 'HevyUnavailable: $reason';
}

class HevyTokens {
  HevyTokens({
    required this.access,
    required this.refresh,
    required this.lifetime,
    this.userId,
    this.username,
  });

  final String access;

  /// Works once. Every refresh returns a new one.
  final String refresh;
  final Duration lifetime;

  /// Only sent when someone signs in, not on a refresh.
  final String? userId;
  final String? username;
}

class HevyWorkout {
  HevyWorkout({required this.id, required this.start, this.created});

  factory HevyWorkout.fromJson(Map<String, dynamic> json) => switch (json) {
    {'id': final String id, 'start_time': final String start} => HevyWorkout(
      id: id,
      start: DateTime.parse(start).toUtc(),
      created: switch (json['created_at']) {
        final String value => DateTime.parse(value).toUtc(),
        _ => null,
      },
    ),
    _ => throw const FormatException('a workout with no id or start time'),
  };

  final String id;
  final DateTime start;
  final DateTime? created;
}

class WorkoutChanges {
  final List<HevyWorkout> saved = [];
  final List<String> deleted = [];
}

class HevyClient {
  HevyClient(this._config, this._http);

  static const _pageSize = 10; // Hevy's maximum
  static const _timeout = Duration(seconds: 15);

  final Config _config;
  final http.Client _http;

  Uri signInUrl(String state) => _config.hevyAuthBase
      .resolve('/oauth/authorize')
      .replace(
        queryParameters: {
          'client_id': _config.hevyClientId,
          'redirect_uri': _config.redirectUri,
          'state': state,
        },
      );

  Future<HevyTokens> exchangeCode(String code) => _requestTokens({
    'grant_type': 'authorization_code',
    'code': code,
    'redirect_uri': _config.redirectUri,
  });

  Future<HevyTokens> refresh(String refreshToken) => _requestTokens({
    'grant_type': 'refresh_token',
    'refresh_token': refreshToken,
  });

  /// The id and username behind an access token.
  Future<({String id, String username})> profile(String accessToken) async {
    final json = await _get('/v1/user/info', {}, accessToken);
    final data = json['data'] as Map<String, dynamic>? ?? json;
    return (
      id: data['id'] as String,
      username: (data['username'] ?? data['name']) as String,
    );
  }

  /// Workouts that started at or after [cutoff]. Hevy lists newest first.
  Future<WorkoutChanges> workoutsSince(
    DateTime cutoff,
    String accessToken,
  ) async {
    final changes = WorkoutChanges();
    for (var page = 1; ; page++) {
      final json = await _get('/v1/workouts', {
        'page': '$page',
        'pageSize': '$_pageSize',
      }, accessToken);
      final workouts = [
        for (final item in json['workouts'] as List? ?? const [])
          HevyWorkout.fromJson(item as Map<String, dynamic>),
      ];
      final recent = workouts.where((w) => !w.start.isBefore(cutoff));
      changes.saved.addAll(recent);
      final pages = json['page_count'] as int? ?? 0;
      if (recent.isEmpty || page >= pages) return changes;
    }
  }

  /// Workouts saved, edited or deleted since [since].
  Future<WorkoutChanges> changesSince(
    DateTime since,
    String accessToken,
  ) async {
    final changes = WorkoutChanges();
    for (var page = 1; ; page++) {
      final json = await _get('/v1/workouts/events', {
        'page': '$page',
        'pageSize': '$_pageSize',
        'since': since.toUtc().toIso8601String(),
      }, accessToken);
      for (final item in json['events'] as List? ?? const []) {
        final event = item as Map<String, dynamic>;
        switch (event['type']) {
          case 'updated':
            changes.saved.add(
              HevyWorkout.fromJson(event['workout'] as Map<String, dynamic>),
            );
          case 'deleted':
            changes.deleted.add(event['id'] as String);
        }
      }
      if (page >= (json['page_count'] as int? ?? 0)) return changes;
    }
  }

  Future<HevyTokens> _requestTokens(Map<String, String> fields) async {
    final response = await _send(
      () => _http.post(
        _config.hevyAuthBase.resolve('/api/token'),
        headers: {'accept': 'application/json'},
        body: {
          ...fields,
          'client_id': _config.hevyClientId,
          'client_secret': _config.hevyClientSecret,
        },
      ),
    );
    if (response.statusCode == 400 || response.statusCode == 401) {
      // Our own ID or secret being wrong says nothing about this person, and
      // must not delete their data.
      if (response.body.contains('_client')) {
        throw HevyUnavailable('Hevy refused our client ID or secret');
      }
      throw HevySignInExpired();
    }
    final json = _decode(response, 'token request');
    final access = json['access_token'];
    final refresh = json['refresh_token'];
    if (access is! String || refresh is! String) {
      throw HevyUnavailable('token response had no tokens');
    }
    return HevyTokens(
      access: access,
      refresh: refresh,
      lifetime: Duration(seconds: json['expires_in'] as int? ?? 3600),
      userId: json['user_id'] as String?,
      username: json['username'] as String?,
    );
  }

  Future<Map<String, dynamic>> _get(
    String path,
    Map<String, String> query,
    String accessToken,
  ) async {
    final response = await _send(
      () => _http.get(
        _config.hevyApiBase
            .resolve(path)
            .replace(queryParameters: query.isEmpty ? null : query),
        headers: {
          'authorization': 'Bearer $accessToken',
          'accept': 'application/json',
        },
      ),
    );
    if (response.statusCode == 401) throw HevySignInExpired();
    return _decode(response, path);
  }

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(_timeout);
    } on TimeoutException {
      throw HevyUnavailable('timed out');
    } on http.ClientException catch (error) {
      throw HevyUnavailable(error.message);
    }
  }

  Map<String, dynamic> _decode(http.Response response, String what) {
    if (response.statusCode != 200) {
      throw HevyUnavailable('$what answered ${response.statusCode}');
    }
    try {
      return jsonDecode(response.body) as Map<String, dynamic>;
    } on FormatException {
      throw HevyUnavailable('$what did not answer with JSON');
    }
  }
}
