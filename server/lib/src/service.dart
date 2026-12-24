import 'package:timezone/timezone.dart' as tz;

import 'hevy.dart';
import 'secrets.dart';
import 'store.dart';
import 'streak.dart';
import 'widget.dart';

/// A request that can't be done, with a message the person can act on.
class Refused implements Exception {
  Refused(this.status, this.message);

  final int status;
  final String message;
}

class Service {
  Service({
    required Store store,
    required HevyClient hevy,
    required TokenCipher cipher,
    DateTime Function()? clock,
  }) : _store = store,
       _hevy = hevy,
       _cipher = cipher,
       _clock = clock ?? DateTime.now;

  static const sessionLength = Duration(days: 60);
  static const appCodeLength = Duration(minutes: 5);
  static const inviteLength = Duration(days: 7);

  /// How much history to read when someone first connects.
  static const _firstSync = Duration(days: 14);
  static const _syncEvery = Duration(seconds: 60);

  /// Ask for changes from a bit before the last sync, so none slip between.
  static const _syncOverlap = Duration(minutes: 5);
  static const _shownWeeks = 12;

  /// After this long without a sync, check that someone is still connected.
  static const _checkAfter = Duration(hours: 12);

  /// How long a disconnected account is kept, without its workouts.
  static const comeBackWithin = Duration(days: 7);

  final Store _store;
  final HevyClient _hevy;
  final TokenCipher _cipher;
  final DateTime Function() _clock;
  final _syncs = <String, Future<bool>>{};

  DateTime get _now => _clock().toUtc();

  // Signing in

  /// Finishes a Hevy sign-in and returns a new session token.
  Future<String> signIn(String code) async =>
      _startSession(await _connect(code));

  /// Finishes a sign-in that the Android app started. The browser can only
  /// hand the app a link, and other apps could claim that link too. So it holds
  /// a short-lived code that is useless without the app's own secret.
  Future<String> signInForApp(String code, String challenge) async {
    final userId = await _connect(code);
    final appCode = randomToken();
    await _store.createAppCode(
      sha256Hex(appCode),
      userId,
      challenge,
      _now.add(appCodeLength),
    );
    return appCode;
  }

  /// Swaps the code from [signInForApp] for a session token.
  Future<String> finishAppSignIn(String appCode, String verifier) async {
    final userId = await _store.useAppCode(
      sha256Hex(appCode),
      sha256Hex(verifier),
      _now,
    );
    if (userId == null) {
      throw Refused(400, 'That sign-in has expired. Connect again.');
    }
    return _startSession(userId);
  }

  /// Saves someone's Hevy tokens and returns their id.
  Future<String> _connect(String code) async {
    final tokens = await _hevy.exchangeCode(code);
    var id = tokens.userId;
    var username = tokens.username;
    if (id == null || username == null) {
      final profile = await _hevy.profile(tokens.access);
      id = profile.id;
      username = profile.username;
    }
    await _store.saveSignIn(
      id: id,
      username: username,
      accessToken: await _cipher.encrypt(tokens.access),
      refreshToken: await _cipher.encrypt(tokens.refresh),
      expiresAt: _now.add(tokens.lifetime),
    );
    return id;
  }

  Future<String> _startSession(String userId) async {
    await _store.deleteExpired(_now);
    final session = randomToken();
    await _store.createSession(
      sha256Hex(session),
      userId,
      _now.add(sessionLength),
    );
    return session;
  }

  Future<User?> userForSession(String token) async {
    final id = await _store.useSession(
      sha256Hex(token),
      _now,
      _now.add(sessionLength),
    );
    return id == null ? null : _store.user(id);
  }

  Future<void> signOut(String token) => _store.deleteSession(sha256Hex(token));

  Future<void> deleteAccount(User user) => _store.deleteUser(user.id);

  // Settings

  Future<void> setTimeZone(User user, String name) async {
    if (!tz.timeZoneDatabase.locations.containsKey(name)) {
      throw Refused(400, 'We don\'t recognise the time zone "$name".');
    }
    if (name != user.timeZone) await _store.setTimeZone(user.id, name);
  }

  /// With a partner, a new goal starts next week, so nobody can lower it on
  /// Sunday to save a streak.
  Future<void> setGoal(User user, int days) async {
    if (days < 1 || days > 7) {
      throw Refused(400, 'Choose between 1 and 7 days a week.');
    }
    final thisWeek = weekOf(_now, tz.getLocation(user.timeZone));
    final goals = await _store.goals(user.id);
    final startsNow = goals.isEmpty || (await _store.pairs(user.id)).isEmpty;
    await _store.setGoal(
      user.id,
      startsNow ? thisWeek : thisWeek.add(const Duration(days: 7)),
      days,
    );
  }

  // Partners

  Future<String> createInvite(User user) async {
    final code = randomToken(12);
    await _store.createInvite(code, user.id, _now.add(inviteLength));
    return code;
  }

  Future<String> inviterName(String code) async {
    final id = await _store.inviter(code, _now);
    final inviter = id == null ? null : await _store.user(id);
    if (inviter == null) throw _inviteGone();
    return inviter.username;
  }

  Future<void> acceptInvite(User user, String code) async {
    switch (await _store.acceptInvite(code, user.id, _now)) {
      case AcceptResult.paired:
        return;
      case AcceptResult.notFound:
        throw _inviteGone();
      case AcceptResult.ownInvite:
        throw Refused(
          409,
          'This is your own invite. Send the link to the person you want to '
          'train with.',
        );
      case AcceptResult.alreadyPaired:
        throw Refused(409, 'You two are already partners.');
    }
  }

  Refused _inviteGone() => Refused(
    404,
    'This invite has expired or was already used. Ask for a new link.',
  );

  Future<void> endPair(User user, int pairId) async {
    if (!await _store.deletePair(pairId, user.id)) {
      throw Refused(404, 'You are no longer partners.');
    }
  }

  // The home screen

  Future<Map<String, dynamic>> home(User user) async {
    final pairs = await _store.pairs(user.id);
    final ids = {user.id, for (final pair in pairs) pair.partnerOf(user.id)};
    final synced = await Future.wait(ids.map(_syncById));
    final now = _now;

    final users = <String, User>{};
    final people = <String, Person>{};
    for (final id in ids) {
      final found = await _store.user(id);
      if (found == null) continue; // They deleted their account just now.
      users[id] = found;
      people[id] = Person(
        location: tz.getLocation(found.timeZone),
        goals: await _store.goals(id),
        trainings: await _store.trainings(id),
      );
    }

    final me = people[user.id]!;
    final week = me.currentWeek(now);
    final myWidget = WidgetWeek.of(me, now);
    final pairsJson = <Map<String, dynamic>>[];
    final widgetPairs = <WidgetPair>[];
    for (final pair in pairs) {
      final id = pair.partnerOf(user.id);
      final partner = people[id];
      if (partner == null) continue;
      final streak = _streak(pair, me, partner, now);
      pairsJson.add(_pair(pair, users[id]!, streak));
      widgetPairs.add(
        widgetPair(
          id: pair.id,
          partner: users[id]!.username,
          partnerNeedsReconnect: users[id]!.needsReconnect,
          me: myWidget,
          them: WidgetWeek.of(partner, now),
          streak: streak,
        ),
      );
    }
    return {
      'username': users[user.id]!.username,
      'needsReconnect': users[user.id]!.needsReconnect,
      'upToDate': synced.every((ok) => ok),
      'today': _date(myWidget.today),
      'thisWeek': _personWeek(myWidget.week),
      'nextGoal': me.goalFor(week.add(const Duration(days: 7))),
      'pairs': pairsJson,
      'widget': widgetFeed(
        username: users[user.id]!.username,
        me: myWidget,
        person: me,
        pairs: widgetPairs,
      ),
    };
  }

  Streak _streak(Pair pair, Person me, Person partner, DateTime now) {
    final mine = weekOf(pair.createdAt, me.location);
    final theirs = weekOf(pair.createdAt, partner.location);
    return streakFor(
      firstWeek: mine.isBefore(theirs) ? mine : theirs,
      a: me,
      b: partner,
      now: now,
    );
  }

  Map<String, dynamic> _pair(Pair pair, User partner, Streak streak) {
    final weeks = streak.weeks;
    final shown = weeks.skip(
      weeks.length > _shownWeeks ? weeks.length - _shownWeeks : 0,
    );
    return {
      'id': pair.id,
      'partner': partner.username,
      'partnerNeedsReconnect': partner.needsReconnect,
      'streak': streak.current,
      'best': streak.best,
      'weeks': [
        for (final week in shown)
          {
            'monday': _date(week.week),
            'status': week.status.name,
            'me': _personWeek(week.a),
            'partner': _personWeek(week.b),
          },
      ],
    };
  }

  Map<String, dynamic> _personWeek(PersonWeek week) => {
    'goal': week.goal,
    'days': week.days,
  };

  String _date(DateTime day) => day.toIso8601String().substring(0, 10);

  // Reading workouts from Hevy

  /// Runs a few times a day. Notices who disconnected in Hevy even when nobody
  /// opens the app, and deletes them once they have not come back.
  Future<void> checkConnections() async {
    for (final id in await _store.notSyncedSince(_now.subtract(_checkAfter))) {
      await _syncById(id);
    }
    await _store.deleteDisconnectedBefore(_now.subtract(comeBackWithin));
  }

  /// How far back to read for someone who just connected, or connected again.
  Future<DateTime> _readFrom(String userId, DateTime now) async {
    var from = now.subtract(_firstSync);
    for (final pair in await _store.pairs(userId)) {
      // The streak's first week can have started up to a week earlier.
      final start = pair.createdAt.subtract(const Duration(days: 8));
      if (start.isBefore(from)) from = start;
    }
    return from;
  }

  /// Called when Hevy tells us about a new workout.
  Future<void> workoutSaved(String userId) async {
    await _syncById(userId, force: true);
  }

  /// Brings one person's workouts up to date, one sync at a time per person.
  /// Returns false when Hevy could not be reached.
  Future<bool> _syncById(String userId, {bool force = false}) async {
    final running = _syncs[userId];
    if (running != null) {
      if (!force) return running;
      await running; // It may have started before the new workout was saved.
    }
    return _syncs[userId] ??= _sync(userId, force: force).whenComplete(() {
      _syncs.remove(userId);
    });
  }

  Future<bool> _sync(String userId, {required bool force}) async {
    final user = await _store.user(userId);
    if (user == null || user.needsReconnect) return true;
    final startedAt = _now;
    final last = user.syncedAt;
    if (!force && last != null && startedAt.difference(last) < _syncEvery) {
      return true;
    }

    final from = await _readFrom(userId, startedAt);
    Future<WorkoutChanges> read(String token) => last == null
        ? _hevy.workoutsSince(from, token)
        : _hevy.changesSince(last.subtract(_syncOverlap), token);

    try {
      WorkoutChanges changes;
      try {
        changes = await read(await _accessToken(user));
      } on HevySignInExpired {
        // Hevy can end a token early, so try once with a fresh one.
        final current = (await _store.user(userId))!;
        changes = await read(await _refresh(current));
      }
      await _store.applyChanges(userId, changes, startedAt);
      return true;
    } on HevySignInExpired {
      await _store.disconnect(userId, _now);
      return true;
    } on HevyUnavailable catch (error) {
      print('Sync failed: $error');
      return false;
    } on FormatException catch (error) {
      print('Sync failed, Hevy sent something unexpected: ${error.message}');
      return false;
    }
  }

  Future<String> _accessToken(User user) async {
    final refreshAt = user.tokenExpiresAt.subtract(const Duration(minutes: 1));
    return _now.isBefore(refreshAt)
        ? _cipher.decrypt(user.accessToken)
        : _refresh(user);
  }

  /// Only ever runs inside a sync, so a refresh token is never used twice.
  Future<String> _refresh(User user) async {
    final tokens = await _hevy.refresh(
      await _cipher.decrypt(user.refreshToken),
    );
    await _store.saveTokens(
      user.id,
      await _cipher.encrypt(tokens.access),
      await _cipher.encrypt(tokens.refresh),
      _now.add(tokens.lifetime),
    );
    return tokens.access;
  }
}
