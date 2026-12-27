import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:postgres/postgres.dart' hide Session;
import 'package:shelf/shelf.dart';
import 'package:spotters_server/fake_hevy.dart';
import 'package:spotters_server/server.dart';
import 'package:test/test.dart';
import 'package:timezone/data/latest_all.dart';

const clientSecret = 'hevy-secret';

/// A browser: it remembers cookies and doesn't follow redirects.
class Browser {
  Browser(this.app);

  final Handler app;
  final cookies = <String, String>{};

  Future<Response> send(
    String method,
    String path, {
    Object? body,
    Map<String, String> headers = const {'x-app': '1'},
  }) async {
    final response = await app(
      Request(
        method,
        Uri.parse('http://localhost$path'),
        headers: {
          ...headers,
          'cookie': [
            for (final cookie in cookies.entries)
              '${cookie.key}=${cookie.value}',
          ].join('; '),
        },
        body: body == null ? null : jsonEncode(body),
      ),
    );
    for (final line in response.headersAll['set-cookie'] ?? <String>[]) {
      final [name, value] = line.split(';').first.split('=');
      value.isEmpty ? cookies.remove(name) : cookies[name] = value;
    }
    return response;
  }

  Future<Map<String, dynamic>> json(
    String method,
    String path, {
    Object? body,
    int status = 200,
  }) async {
    final response = await send(method, path, body: body);
    final text = await response.readAsString();
    expect(response.statusCode, status, reason: text);
    return jsonDecode(text) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> home() => json('GET', '/api/home');
}

void main() {
  final databaseUrl = Platform.environment['TEST_DATABASE_URL'];
  if (databaseUrl == null) {
    test('server', () {}, skip: 'Set TEST_DATABASE_URL to an empty database.');
    return;
  }

  late Pool<void> pool;
  late Store store;
  late FakeHevy fake;
  late Handler app;
  late Service service;
  late DateTime now;

  setUpAll(() async {
    initializeTimeZones();
    pool = Pool.withUrl(databaseUrl);
    store = Store(pool);
    await store.createTables();
  });
  tearDownAll(() => store.close());

  setUp(() async {
    await pool.execute('truncate users cascade');
    now = DateTime.utc(2026, 12, 9, 12); // A Wednesday.
    fake = FakeHevy(
      clientId: 'client',
      clientSecret: clientSecret,
      clock: () => now,
    )..addPerson('alex');
    fake.addPerson('sam');

    final config = Config(
      appUrl: Uri.parse('https://app.test'),
      databaseUrl: databaseUrl,
      hevyClientId: 'client',
      hevyClientSecret: clientSecret,
      tokenKey: List.filled(32, 7),
      operator: 'Someone <b>',
      contactEmail: 'privacy@app.test',
      androidAppUrl: Uri.parse('https://files.test/gym-partners.apk'),
    );
    final client = MockClient((request) async {
      final response = await fake.handler(
        Request(
          request.method,
          request.url,
          headers: request.headers,
          body: request.bodyBytes,
        ),
      );
      return http.Response(await response.readAsString(), response.statusCode);
    });
    final hevy = HevyClient(config, client);
    service = Service(
      store: store,
      hevy: hevy,
      cipher: TokenCipher(config.tokenKey),
      clock: () => now,
    );
    app = buildApp(config, service, hevy);
  });

  Future<Browser> connect(String username, {int? goal, String? invite}) async {
    final browser = Browser(app);
    final login = await browser.send(
      'GET',
      '/auth/login${invite == null ? '' : '?invite=$invite'}',
    );
    final state = Uri.parse(
      login.headers['location']!,
    ).queryParameters['state'];
    final back = await browser.send(
      'GET',
      '/auth/callback?state=$state&code=${fake.codeFor(username)}',
    );
    expect(
      back.headers['location'],
      'https://app.test/${invite == null ? '' : '?invite=$invite'}',
    );
    if (goal != null) {
      await browser.json('PUT', '/api/goal', body: {'days': goal});
    }
    return browser;
  }

  Future<String> invite(Browser from) async {
    final url = (await from.json('POST', '/api/invites'))['url'] as String;
    return Uri.parse(url).pathSegments.last;
  }

  Future<(Browser, Browser)> partners({int alex = 2, int sam = 1}) async {
    final a = await connect('alex', goal: alex);
    final code = await invite(a);
    final b = await connect('sam', goal: sam, invite: code);
    await b.json('POST', '/api/invites/$code/accept');
    return (a, b);
  }

  Map<String, dynamic> pairIn(Map<String, dynamic> home) =>
      (home['pairs'] as List).single as Map<String, dynamic>;

  void log(String who, int daysAgo) {
    final start = now.subtract(Duration(days: daysAgo));
    fake.logWorkout(who, start, saved: start);
  }

  test('two partners build a streak with their own goals', () async {
    log('alex', 1);
    log('sam', 0);
    final (alex, sam) = await partners(alex: 2, sam: 1);

    var pair = pairIn(await alex.home());
    expect(pair['partner'], 'sam');
    expect(pair['streak'], 0);
    final week = (pair['weeks'] as List).single as Map;
    expect(week['me'], {
      'goal': 2,
      'days': [false, true, false, false, false, false, false],
    });
    expect(week['partner'], {
      'goal': 1,
      'days': [false, false, true, false, false, false, false],
    });

    log('alex', 0);
    now = now.add(const Duration(minutes: 2));
    pair = pairIn(await sam.home());
    expect(pair['streak'], 1, reason: 'sam sees alex\'s new workout');
    expect(pair['partner'], 'alex');
  });

  test('a deleted workout stops counting', () async {
    final workout = fake.logWorkout('alex', now);
    log('sam', 0);
    final (alex, _) = await partners(alex: 1);
    expect(pairIn(await alex.home())['streak'], 1);

    now = now.add(const Duration(minutes: 2));
    workout
      ..deleted = true
      ..updated = now;
    expect(pairIn(await alex.home())['streak'], 0);
  });

  test('reads every page of a long history, then only the changes', () async {
    for (var i = 0; i < 25; i++) {
      fake.logWorkout('alex', now.subtract(Duration(hours: i)), saved: now);
    }
    final alex = await connect('alex', goal: 3);
    await alex.home();
    expect(fake.calls.where((c) => c == '/v1/workouts'), hasLength(3));

    await alex.home();
    expect(fake.calls.where((c) => c.endsWith('events')), isEmpty);
    now = now.add(const Duration(minutes: 2));
    final home = await alex.home();
    expect(fake.calls.where((c) => c == '/v1/workouts'), hasLength(3));
    // 25 changes since the overlap, ten to a page.
    expect(fake.calls.where((c) => c.endsWith('events')), hasLength(3));
    expect((home['thisWeek'] as Map)['days'], [
      false,
      true,
      true,
      false,
      false,
      false,
      false,
    ]);
  });

  group('goals', () {
    test('can change freely before there is a partner', () async {
      final alex = await connect('alex', goal: 5);
      await alex.json('PUT', '/api/goal', body: {'days': 3});
      expect(((await alex.home())['thisWeek'] as Map)['goal'], 3);
    });

    test('start next week once there is a partner', () async {
      final (alex, _) = await partners(alex: 4);
      await alex.json('PUT', '/api/goal', body: {'days': 1});
      final home = await alex.home();
      expect((home['thisWeek'] as Map)['goal'], 4);
      expect(home['nextGoal'], 1);

      now = now.add(const Duration(days: 7));
      expect(((await alex.home())['thisWeek'] as Map)['goal'], 1);
    });

    test('must be 1 to 7 days', () async {
      final alex = await connect('alex');
      for (final days in [0, 8, 'three', null]) {
        await alex.json('PUT', '/api/goal', body: {'days': days}, status: 400);
      }
    });
  });

  group('invites', () {
    test('show who sent them, and work once', () async {
      fake.addPerson('jo');
      final alex = await connect('alex', goal: 1);
      final code = await invite(alex);
      final peek = await Browser(app).json('GET', '/api/invites/$code');
      expect(peek, {'from': 'alex'});

      final sam = await connect('sam');
      await sam.json('POST', '/api/invites/$code/accept');
      final jo = await connect('jo');
      await jo.json('POST', '/api/invites/$code/accept', status: 404);
      expect((await alex.home())['pairs'], hasLength(1));
    });

    test('expire after a week', () async {
      final alex = await connect('alex');
      final code = await invite(alex);
      now = now.add(const Duration(days: 8));
      await alex.json('GET', '/api/invites/$code', status: 404);
    });

    test('can\'t pair you with yourself, or twice', () async {
      final (alex, sam) = await partners();
      final code = await invite(alex);
      await alex.json('POST', '/api/invites/$code/accept', status: 409);
      await sam.json('POST', '/api/invites/$code/accept', status: 409);
      expect((await alex.home())['pairs'], hasLength(1));
    });
  });

  test('only the two partners can end a pair', () async {
    fake.addPerson('jo');
    final (alex, sam) = await partners();
    final id = pairIn(await alex.home())['id'];
    final jo = await connect('jo');
    await jo.json('DELETE', '/api/pairs/$id', status: 404);
    await sam.json('DELETE', '/api/pairs/$id');
    expect((await alex.home())['pairs'], isEmpty);
  });

  group('signing in', () {
    test('refuses a callback that this browser did not start', () async {
      final browser = Browser(app);
      final response = await browser.send(
        'GET',
        '/auth/callback?state=guess&code=${fake.codeFor('alex')}',
      );
      expect(response.headers['location'], 'https://app.test/?signin=failed');
      expect(browser.cookies, isEmpty);
    });

    test('saying no on Hevy\'s page keeps the invite', () async {
      final browser = Browser(app);
      final code = 'abcdefghijklmnop';
      await browser.send('GET', '/auth/login?invite=$code');
      final response = await browser.send(
        'GET',
        '/auth/callback?error=access_denied',
      );
      expect(Uri.parse(response.headers['location']!).queryParameters, {
        'invite': code,
        'signin': 'failed',
      });
    });

    test('uses safe cookies', () async {
      final response = await Browser(app).send('GET', '/auth/login');
      expect(
        response.headers['set-cookie'],
        allOf(contains('HttpOnly'), contains('Secure'), contains('Lax')),
      );
    });

    test('lasts as long as someone keeps using it', () async {
      final alex = await connect('alex');
      now = now.add(const Duration(days: 40));
      await alex.json('GET', '/api/home');
      now = now.add(const Duration(days: 40));
      await alex.json('GET', '/api/home');
      now = now.add(const Duration(days: 61));
      await alex.json('GET', '/api/home', status: 401);
    });

    test('signing out ends the session', () async {
      final alex = await connect('alex');
      final kept = Map.of(alex.cookies);
      await alex.json('POST', '/api/sign-out');
      expect(alex.cookies, isEmpty);
      alex.cookies.addAll(kept);
      await alex.json('GET', '/api/home', status: 401);
    });
  });

  group('Hevy tokens', () {
    test('are not stored in readable form', () async {
      await connect('alex');
      final user = await store.user('id-alex');
      expect(user!.accessToken, isNot(contains('access')));
      expect(user.refreshToken, isNot(contains('refresh')));
    });

    test('are refreshed when they run out or end early', () async {
      final alex = await connect('alex', goal: 1);
      await alex.home();
      now = now.add(const Duration(hours: 2));
      expect((await alex.home())['needsReconnect'], isFalse);

      now = now.add(const Duration(minutes: 5));
      fake.expireAccess();
      log('alex', 0);
      final home = await alex.home();
      expect(home['needsReconnect'], isFalse);
      expect(((home['thisWeek'] as Map)['days'] as List)[2], isTrue);
    });

    test('that were revoked ask that person to reconnect', () async {
      final (alex, sam) = await partners();
      await alex.home();
      now = now.add(const Duration(hours: 2));
      fake.revokeAll();
      expect((await alex.home())['needsReconnect'], isTrue);
      expect(pairIn(await sam.home())['partnerNeedsReconnect'], isTrue);

      final again = await connect('alex');
      expect((await again.home())['needsReconnect'], isFalse);
      expect((await again.home())['pairs'], hasLength(1));
    });

    test('that were revoked delete what came from Hevy, even when nobody opens '
        'the app', () async {
      log('alex', 20);
      log('alex', 0);
      log('sam', 0);
      final (alex, sam) = await partners(alex: 1, sam: 1);
      expect(pairIn(await alex.home())['streak'], 1);
      expect(pairIn(await sam.home())['streak'], 1);

      now = now.add(const Duration(days: 1));
      fake.revoke('alex');
      await service.checkConnections();
      expect(await store.trainings('id-alex'), isEmpty);
      expect(await store.trainings('id-sam'), hasLength(1));
      final user = await store.user('id-alex');
      expect((user!.accessToken, user.refreshToken), ('', ''));

      // Back within 7 days, so everything returns.
      now = now.add(const Duration(days: 6));
      await service.checkConnections();
      final again = await connect('alex');
      expect(pairIn(await again.home())['streak'], 1);

      fake.revoke('alex');
      now = now.add(const Duration(days: 1));
      await service.checkConnections();
      now = now.add(const Duration(days: 8));
      await service.checkConnections();
      expect(await store.user('id-alex'), isNull);
      expect((await sam.home())['pairs'], isEmpty);
    });

    test('are kept when our own secret is refused', () async {
      log('alex', 0);
      final alex = await connect('alex', goal: 1);
      await alex.home();
      now = now.add(const Duration(hours: 2));
      fake.refuseClient = true;
      final home = await alex.home();
      expect(home['needsReconnect'], isFalse);
      expect(home['upToDate'], isFalse);
      expect(await store.trainings('id-alex'), hasLength(1));
    });

    test('opening two tabs at once refreshes only once', () async {
      final alex = await connect('alex', goal: 1);
      await alex.home();
      now = now.add(const Duration(hours: 2));
      final before = fake.calls.where((c) => c == '/api/token').length;
      final homes = await Future.wait([alex.home(), alex.home()]);
      expect(homes.map((h) => h['needsReconnect']), everyElement(isFalse));
      expect(fake.calls.where((c) => c == '/api/token').length, before + 1);
    });
  });

  test('still shows what we know when Hevy is down', () async {
    log('alex', 0);
    final alex = await connect('alex', goal: 1);
    await alex.home();
    now = now.add(const Duration(minutes: 5));
    fake.down = true;
    final home = await alex.home();
    expect(home['upToDate'], isFalse);
    expect(home['needsReconnect'], isFalse);
    expect(((home['thisWeek'] as Map)['days'] as List)[2], isTrue);
  });

  group('webhook', () {
    Future<int> post(String body, String? signature) async {
      final response = await app(
        Request(
          'POST',
          Uri.parse('http://localhost/webhook/hevy'),
          headers: {'hevy-signature': ?signature},
          body: body,
        ),
      );
      return response.statusCode;
    }

    test('refuses a missing or wrong signature', () async {
      expect(await post('{}', null), 401);
      expect(await post('{}', 'sha256=00'), 401);
    });

    test('reads the new workout straight away', () async {
      final alex = await connect('alex', goal: 1);
      await alex.home();
      final workout = fake.logWorkout('alex', now);
      fake.webhook = Uri.parse('http://unused.test');
      await http.runWithClient(
        () => fake.announce('alex', workout),
        () => MockClient((request) async {
          final status = await post(
            request.body,
            request.headers['hevy-signature'],
          );
          return http.Response('', status);
        }),
      );
      // The clock has not moved, so only the webhook can have caused this.
      for (var i = 0; i < 100; i++) {
        if ((await store.trainings('id-alex')).isNotEmpty) break;
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(((await alex.home())['thisWeek'] as Map)['goal'], 1);
      expect(await store.trainings('id-alex'), hasLength(1));
    });
  });

  test('the page to share offers only the versions that exist', () async {
    final page = await (await Browser(app).send('GET', '/get')).readAsString();
    expect(page, contains('href="https://files.test/gym-partners.apk"'));
    expect(page, contains('Open in the browser'));
    expect(page, isNot(contains('iPhone')));
  });

  test('has a privacy notice', () async {
    final page = await (await Browser(
      app,
    ).send('GET', '/privacy')).readAsString();
    expect(page, contains('mailto:privacy@app.test'));
    expect(page, contains('Someone &lt;b&gt;'));
  });

  group('the phone app', () {
    final challenge = sha256.convert(utf8.encode('secret')).toString();

    Future<Uri> signIn(String username) async {
      final browser = Browser(app);
      final login = await browser.send('GET', '/auth/login?app=$challenge');
      final state = Uri.parse(
        login.headers['location']!,
      ).queryParameters['state'];
      final page = await browser.send(
        'GET',
        '/auth/callback?state=$state&code=${fake.codeFor(username)}',
      );
      expect(browser.cookies, isNot(contains('session')));
      final html = await page.readAsString();
      return Uri.parse(RegExp('href="([^"]+)"').firstMatch(html)![1]!);
    }

    test('signs in through the browser and reads the widget data', () async {
      log('alex', 0);
      await partners(alex: 3);
      final link = await signIn('alex');
      expect(link.scheme, 'spotters');
      final body = {'code': link.queryParameters['code'], 'verifier': 'secret'};
      final phone = Browser(app);
      final session = await phone.json('POST', '/api/app-session', body: body);
      expect(phone.cookies, isEmpty);

      final response = await phone.send(
        'GET',
        '/api/home',
        headers: {'authorization': 'Bearer ${session['token']}'},
      );
      final home = jsonDecode(await response.readAsString());
      final widget = (home as Map<String, dynamic>)['widget'] as Map;
      expect(widget['headline'], '2 more days to go');
      expect(widget['goal'], 3);
      expect(((widget['pairs'] as List).single as Map)['state'], 'open');

      // The code only works once.
      await phone.json('POST', '/api/app-session', body: body, status: 400);
    });

    test('is the only one that can use the code', () async {
      final link = await signIn('alex');
      final code = link.queryParameters['code'];
      await Browser(app).json(
        'POST',
        '/api/app-session',
        body: {'code': code, 'verifier': 'a guess'},
        status: 400,
      );
    });

    test('hears about it when someone says no', () async {
      final browser = Browser(app);
      await browser.send('GET', '/auth/login?app=$challenge');
      final page = await browser.send('GET', '/auth/callback?error=no');
      expect(
        await page.readAsString(),
        contains('spotters://signed-in?failed'),
      );
    });
  });

  test('time zones decide which day a workout is on', () async {
    now = DateTime.utc(2026, 12, 9, 2); // Tuesday evening in New York.
    log('alex', 0);
    final alex = await connect('alex', goal: 1);
    await alex.json(
      'PUT',
      '/api/time-zone',
      body: {'timeZone': 'America/New_York'},
    );
    final home = await alex.home();
    expect(home['today'], '2026-12-08');
    expect(((home['thisWeek'] as Map)['days'] as List)[1], isTrue);
    await alex.json(
      'PUT',
      '/api/time-zone',
      body: {'timeZone': 'Mars/Base'},
      status: 400,
    );
  });

  test('deleting an account removes everything about that person', () async {
    log('alex', 0);
    final (alex, sam) = await partners();
    await alex.home();
    await alex.json('DELETE', '/api/account');
    expect(await store.user('id-alex'), isNull);
    expect(await store.trainings('id-alex'), isEmpty);
    expect((await sam.home())['pairs'], isEmpty);
  });

  test('other websites cannot change anything', () async {
    final alex = await connect('alex', goal: 2);
    final response = await alex.send('DELETE', '/api/account', headers: {});
    expect(response.statusCode, 403);
    expect(await store.user('id-alex'), isNotNull);
  });

  test('strangers get nothing', () async {
    await Browser(app).json('GET', '/api/home', status: 401);
    await Browser(app).json('POST', '/api/invites', status: 401);
  });
}
