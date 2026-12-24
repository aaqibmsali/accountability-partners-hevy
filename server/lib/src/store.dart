import 'package:postgres/postgres.dart';

import 'hevy.dart';
import 'streak.dart';

class User {
  User({
    required this.id,
    required this.username,
    required this.timeZone,
    required this.accessToken,
    required this.refreshToken,
    required this.tokenExpiresAt,
    required this.syncedAt,
    required this.disconnectedAt,
  });

  /// Hevy's own user id.
  final String id;
  final String username;

  /// An IANA name, such as "Europe/London".
  final String timeZone;

  /// Both tokens are encrypted.
  final String accessToken;
  final String refreshToken;
  final DateTime tokenExpiresAt;
  final DateTime? syncedAt;

  /// When Hevy stopped accepting our access, if it did.
  final DateTime? disconnectedAt;

  bool get needsReconnect => disconnectedAt != null;
}

class Pair {
  Pair(this.id, this.userA, this.userB, this.createdAt);

  final int id;
  final String userA;
  final String userB;
  final DateTime createdAt;

  bool includes(String userId) => userA == userId || userB == userId;
  String partnerOf(String userId) => userA == userId ? userB : userA;
}

enum AcceptResult { paired, alreadyPaired, notFound, ownInvite }

const _schema = '''
create table if not exists users (
  id text primary key,
  username text not null,
  time_zone text not null default 'UTC',
  access_token text not null,
  refresh_token text not null,
  token_expires_at timestamptz not null,
  synced_at timestamptz,
  disconnected_at timestamptz
);
create table if not exists goals (
  user_id text not null references users on delete cascade,
  week date not null,
  days smallint not null check (days between 1 and 7),
  primary key (user_id, week)
);
create table if not exists workouts (
  user_id text not null references users on delete cascade,
  id text not null,
  started_at timestamptz not null,
  created_at timestamptz,
  primary key (user_id, id)
);
create table if not exists invites (
  code text primary key,
  inviter_id text not null references users on delete cascade,
  expires_at timestamptz not null
);
create table if not exists pairs (
  id bigint generated always as identity primary key,
  user_a text not null references users on delete cascade,
  user_b text not null references users on delete cascade,
  created_at timestamptz not null,
  check (user_a < user_b),
  unique (user_a, user_b)
);
create index if not exists pairs_user_b on pairs (user_b);
create table if not exists sessions (
  token_hash text primary key,
  user_id text not null references users on delete cascade,
  expires_at timestamptz not null
);
create table if not exists app_codes (
  code_hash text primary key,
  user_id text not null references users on delete cascade,
  challenge text not null,
  expires_at timestamptz not null
);
''';

/// Everything we keep, in Postgres. Of each workout we store only its id and
/// times: never exercises, weights or notes.
class Store {
  Store(this._db);

  final Pool<void> _db;

  Future<void> createTables() =>
      _db.execute(_schema, queryMode: QueryMode.simple);

  Future<void> close() => _db.close();

  Future<List<Map<String, dynamic>>> _query(
    String sql,
    Map<String, Object?> parameters, [
    Session? session,
  ]) async {
    final rows = await (session ?? _db).execute(
      Sql.named(sql),
      parameters: parameters,
    );
    return [for (final row in rows) row.toColumnMap()];
  }

  // Users

  Future<void> saveSignIn({
    required String id,
    required String username,
    required String accessToken,
    required String refreshToken,
    required DateTime expiresAt,
  }) => _query(
    '''
    insert into users
      (id, username, access_token, refresh_token, token_expires_at)
    values (@id, @username, @access, @refresh, @expires:timestamptz)
    on conflict (id) do update set
      username = excluded.username,
      access_token = excluded.access_token,
      refresh_token = excluded.refresh_token,
      token_expires_at = excluded.token_expires_at,
      disconnected_at = null
    ''',
    {
      'id': id,
      'username': username,
      'access': accessToken,
      'refresh': refreshToken,
      'expires': expiresAt,
    },
  );

  Future<void> saveTokens(
    String userId,
    String accessToken,
    String refreshToken,
    DateTime expiresAt,
  ) => _query(
    '''
    update users set access_token = @access, refresh_token = @refresh,
      token_expires_at = @expires:timestamptz
    where id = @id
    ''',
    {
      'id': userId,
      'access': accessToken,
      'refresh': refreshToken,
      'expires': expiresAt,
    },
  );

  Future<User?> user(String id) async {
    final rows = await _query('select * from users where id = @id', {'id': id});
    if (rows.isEmpty) return null;
    final row = rows.single;
    return User(
      id: row['id'] as String,
      username: row['username'] as String,
      timeZone: row['time_zone'] as String,
      accessToken: row['access_token'] as String,
      refreshToken: row['refresh_token'] as String,
      tokenExpiresAt: row['token_expires_at'] as DateTime,
      syncedAt: row['synced_at'] as DateTime?,
      disconnectedAt: row['disconnected_at'] as DateTime?,
    );
  }

  Future<void> setTimeZone(String userId, String timeZone) => _query(
    'update users set time_zone = @zone where id = @id',
    {'id': userId, 'zone': timeZone},
  );

  /// Deletes what we read from Hevy, and the tokens. The rest stays for a while,
  /// so that connecting again can bring the streaks back.
  Future<void> disconnect(String userId, DateTime now) => _db.runTx((tx) async {
    await _query('delete from workouts where user_id = @id', {
      'id': userId,
    }, tx);
    await _query(
      "update users set access_token = '', refresh_token = '', "
      'synced_at = null, disconnected_at = @now:timestamptz where id = @id',
      {'id': userId, 'now': now},
      tx,
    );
  });

  /// Connected people whose workouts were last read before [time].
  Future<List<String>> notSyncedSince(DateTime time) async {
    final rows = await _query(
      'select id from users where disconnected_at is null '
      'and (synced_at is null or synced_at < @time:timestamptz)',
      {'time': time},
    );
    return [for (final row in rows) row['id'] as String];
  }

  Future<void> deleteDisconnectedBefore(DateTime time) => _query(
    'delete from users where disconnected_at < @time:timestamptz',
    {'time': time},
  );

  /// Also removes their goals, workouts, invites, pairs and sessions.
  Future<void> deleteUser(String userId) =>
      _query('delete from users where id = @id', {'id': userId});

  // Goals

  Future<List<Goal>> goals(String userId) async {
    final rows = await _query(
      'select week, days from goals where user_id = @id order by week',
      {'id': userId},
    );
    return [
      for (final row in rows) Goal(row['week'] as DateTime, row['days'] as int),
    ];
  }

  /// Sets the goal from [week] on, replacing anything planned after it.
  Future<void> setGoal(String userId, DateTime week, int days) =>
      _db.runTx((tx) async {
        await _query(
          'delete from goals where user_id = @id and week >= @week:date',
          {'id': userId, 'week': week},
          tx,
        );
        await _query(
          'insert into goals (user_id, week, days) '
          'values (@id, @week:date, @days:int2)',
          {'id': userId, 'week': week, 'days': days},
          tx,
        );
      });

  // Workouts

  Future<List<Training>> trainings(String userId) async {
    final rows = await _query(
      'select started_at, created_at from workouts where user_id = @id',
      {'id': userId},
    );
    return [
      for (final row in rows)
        Training(row['started_at'] as DateTime, row['created_at'] as DateTime?),
    ];
  }

  Future<void> applyChanges(
    String userId,
    WorkoutChanges changes,
    DateTime syncedAt,
  ) => _db.runTx((tx) async {
    for (final workout in changes.saved) {
      await _query(
        '''
        insert into workouts (user_id, id, started_at, created_at)
        values (@user, @id, @start:timestamptz, @created:timestamptz)
        on conflict (user_id, id) do update set
          started_at = excluded.started_at, created_at = excluded.created_at
        ''',
        {
          'user': userId,
          'id': workout.id,
          'start': workout.start,
          'created': workout.created,
        },
        tx,
      );
    }
    for (final id in changes.deleted) {
      await _query('delete from workouts where user_id = @user and id = @id', {
        'user': userId,
        'id': id,
      }, tx);
    }
    await _query(
      'update users set synced_at = @at:timestamptz where id = @user',
      {'user': userId, 'at': syncedAt},
      tx,
    );
  });

  // Invites and pairs

  Future<void> createInvite(String code, String inviterId, DateTime expires) =>
      _query(
        'insert into invites (code, inviter_id, expires_at) '
        'values (@code, @inviter, @expires:timestamptz)',
        {'code': code, 'inviter': inviterId, 'expires': expires},
      );

  /// The id of whoever sent the invite, if it can still be used.
  Future<String?> inviter(String code, DateTime now) async {
    final rows = await _query(
      'select inviter_id from invites '
      'where code = @code and expires_at > @now:timestamptz',
      {'code': code, 'now': now},
    );
    return rows.isEmpty ? null : rows.single['inviter_id'] as String;
  }

  /// Uses up the invite and pairs the two people, or does neither.
  Future<AcceptResult> acceptInvite(String code, String userId, DateTime now) =>
      _db.runTx((tx) async {
        final invites = await _query(
          'select inviter_id from invites where code = @code '
          'and expires_at > @now:timestamptz for update',
          {'code': code, 'now': now},
          tx,
        );
        if (invites.isEmpty) return AcceptResult.notFound;
        final inviterId = invites.single['inviter_id'] as String;
        if (inviterId == userId) return AcceptResult.ownInvite;
        // Postgres orders the pair, so its collation decides, not Dart's.
        final created = await _query(
          '''
          insert into pairs (user_a, user_b, created_at)
          values (least(@me::text, @them::text), greatest(@me::text, @them::text),
            @now:timestamptz)
          on conflict (user_a, user_b) do nothing
          returning id
          ''',
          {'me': userId, 'them': inviterId, 'now': now},
          tx,
        );
        if (created.isEmpty) return AcceptResult.alreadyPaired;
        await _query('delete from invites where code = @code', {
          'code': code,
        }, tx);
        return AcceptResult.paired;
      });

  Future<List<Pair>> pairs(String userId) async {
    final rows = await _query(
      'select * from pairs where user_a = @id or user_b = @id order by id',
      {'id': userId},
    );
    return [
      for (final row in rows)
        Pair(
          row['id'] as int,
          row['user_a'] as String,
          row['user_b'] as String,
          row['created_at'] as DateTime,
        ),
    ];
  }

  /// Ends a pair that [userId] is part of. False when there is no such pair.
  Future<bool> deletePair(int pairId, String userId) async {
    final rows = await _query(
      'delete from pairs where id = @pair:int8 '
      'and (user_a = @id or user_b = @id) returning id',
      {'pair': pairId, 'id': userId},
    );
    return rows.isNotEmpty;
  }

  // Sessions

  Future<void> createSession(String hash, String userId, DateTime expires) =>
      _query(
        'insert into sessions (token_hash, user_id, expires_at) '
        'values (@hash, @user, @expires:timestamptz)',
        {'hash': hash, 'user': userId, 'expires': expires},
      );

  /// Whose session this is. Using it keeps it going until [expires].
  Future<String?> useSession(
    String hash,
    DateTime now,
    DateTime expires,
  ) async {
    final rows = await _query(
      'update sessions set expires_at = @expires:timestamptz '
      'where token_hash = @hash and expires_at > @now:timestamptz '
      'returning user_id',
      {'hash': hash, 'now': now, 'expires': expires},
    );
    return rows.isEmpty ? null : rows.single['user_id'] as String;
  }

  Future<void> deleteSession(String hash) =>
      _query('delete from sessions where token_hash = @hash', {'hash': hash});

  Future<void> createAppCode(
    String hash,
    String userId,
    String challenge,
    DateTime expires,
  ) => _query(
    'insert into app_codes (code_hash, user_id, challenge, expires_at) '
    'values (@hash, @user, @challenge, @expires:timestamptz)',
    {'hash': hash, 'user': userId, 'challenge': challenge, 'expires': expires},
  );

  /// Uses up a code. Null when it is unknown, expired or not for this app.
  Future<String?> useAppCode(
    String hash,
    String challenge,
    DateTime now,
  ) async {
    final rows = await _query(
      'delete from app_codes where code_hash = @hash '
      'returning user_id, challenge, expires_at',
      {'hash': hash},
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    final valid =
        row['challenge'] == challenge &&
        now.isBefore(row['expires_at'] as DateTime);
    return valid ? row['user_id'] as String : null;
  }

  Future<void> deleteExpired(DateTime now) async {
    for (final table in ['sessions', 'invites', 'app_codes']) {
      await _query('delete from $table where expires_at <= @now:timestamptz', {
        'now': now,
      });
    }
  }
}
