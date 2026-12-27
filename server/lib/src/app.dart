import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_static/shelf_static.dart';

import 'config.dart';
import 'get_page.dart';
import 'privacy_page.dart';
import 'hevy.dart';
import 'secrets.dart';
import 'service.dart';
import 'store.dart';

const _sessionCookie = 'session';
const _stateCookie = 'oauth_state';
const _appCookie = 'oauth_app';
const _maxBody = 64 * 1024;

/// The hex SHA-256 of a secret that only the phone app knows.
final _challenge = RegExp(r'^[0-9a-f]{64}$');
final _inviteCode = RegExp(r'^[A-Za-z0-9_-]{10,40}$');

/// All of the server's routes.
Handler buildApp(Config config, Service service, HevyClient hevy) {
  String cookie(String name, String value, Duration age) => [
    '$name=$value',
    'Path=/',
    'HttpOnly',
    'SameSite=Lax',
    'Max-Age=${age.inSeconds}',
    if (config.secureCookies) 'Secure',
  ].join('; ');

  Response goHome(
    Map<String, String> query, [
    List<String> cookies = const [],
  ]) => Response.found(
    config.appUrl.replace(
      path: '/',
      queryParameters: query.isEmpty ? null : query,
    ),
    headers: {'set-cookie': cookies},
  );

  /// Wraps routes that need someone to be signed in.
  Future<Response> Function(Request) signedIn(
    Future<Response> Function(Request request, User user) handler,
  ) => (request) async {
    final token = _sessionToken(request);
    final user = token == null ? null : await service.userForSession(token);
    if (user == null) throw Refused(401, 'Connect with Hevy first.');
    return handler(request, user);
  };

  final router = Router(notFoundHandler: _notFound)
    ..get('/healthz', (Request _) => _json({'ok': true}))
    ..get('/get', (Request _) {
      return Response.ok(
        getPage(iPhone: config.iPhoneAppUrl, android: config.androidAppUrl),
        headers: {'content-type': 'text/html; charset=utf-8'},
      );
    })
    ..get('/privacy', (Request _) {
      return Response.ok(
        privacyPage(operator: config.operator, email: config.contactEmail),
        headers: {'content-type': 'text/html; charset=utf-8'},
      );
    })
    ..get('/auth/login', (Request request) {
      final invite = request.url.queryParameters['invite'] ?? '';
      final state = randomToken();
      final kept = _inviteCode.hasMatch(invite) ? '$state.$invite' : state;
      const age = Duration(minutes: 10);
      final app = request.url.queryParameters['app'] ?? '';
      return Response.found(
        hevy.signInUrl(state),
        headers: {
          'set-cookie': [
            cookie(_stateCookie, kept, age),
            _challenge.hasMatch(app)
                ? cookie(_appCookie, app, age)
                : cookie(_appCookie, '', Duration.zero),
          ],
        },
      );
    })
    ..get('/auth/callback', (Request request) async {
      final query = request.url.queryParameters;
      final kept = (_cookies(request)[_stateCookie] ?? '').split('.');
      final backToInvite = {if (kept.length == 2) 'invite': kept[1]};
      final clearState = cookie(_stateCookie, '', Duration.zero);
      final code = query['code'];
      final app = _cookies(request)[_appCookie] ?? '';
      Response failed() => app.isEmpty
          ? goHome({...backToInvite, 'signin': 'failed'}, [clearState])
          : _openApp({'failed': '1'});
      if (code == null ||
          kept.first.isEmpty ||
          !constantTimeEquals(kept.first, query['state'] ?? '')) {
        // They said no on Hevy's page, or this link wasn't started here.
        return failed();
      }
      try {
        if (app.isNotEmpty) {
          return _openApp({'code': await service.signInForApp(code, app)});
        }
        final session = await service.signIn(code);
        return goHome(backToInvite, [
          clearState,
          cookie(_sessionCookie, session, Service.sessionLength),
        ]);
      } on Exception catch (error) {
        print('Sign-in failed: ${error.runtimeType}');
        return failed();
      }
    })
    ..post('/webhook/hevy', (Request request) async {
      final body = await _readBody(request);
      final signature = request.headers['hevy-signature'];
      if (!validWebhookSignature(body, signature, config.hevyClientSecret)) {
        return Response.unauthorized('Bad signature');
      }
      // Hevy wants a quick answer, so the reading happens afterwards.
      if (_decodeObject(body) case {
        'type': 'workout.created',
        'userId': final String userId,
      }) {
        unawaited(
          service.workoutSaved(userId).catchError((Object error) {
            print('Webhook sync failed: $error');
          }),
        );
      }
      return Response.ok('ok');
    })
    ..get('/invite/<code>', (Request _, String code) {
      return goHome({if (_inviteCode.hasMatch(code)) 'invite': code});
    })
    ..get(
      '/api/home',
      signedIn((_, user) async {
        return _json(await service.home(user));
      }),
    )
    ..put(
      '/api/time-zone',
      signedIn((request, user) async {
        final body = _decodeObject(await _readBody(request));
        await service.setTimeZone(user, '${body['timeZone']}');
        return _json({});
      }),
    )
    ..put(
      '/api/goal',
      signedIn((request, user) async {
        final body = _decodeObject(await _readBody(request));
        final days = body['days'];
        await service.setGoal(user, days is int ? days : 0);
        return _json({});
      }),
    )
    ..post(
      '/api/invites',
      signedIn((_, user) async {
        final code = await service.createInvite(user);
        return _json({
          'url': config.appUrl.resolve('/invite/$code').toString(),
        });
      }),
    )
    ..get('/api/invites/<code>', (Request _, String code) async {
      return _json({'from': await service.inviterName(code)});
    })
    ..post('/api/invites/<code>/accept', (Request request, String code) {
      return signedIn((_, user) async {
        await service.acceptInvite(user, code);
        return _json({});
      })(request);
    })
    ..delete('/api/pairs/<id>', (Request request, String id) {
      return signedIn((_, user) async {
        await service.endPair(user, int.tryParse(id) ?? 0);
        return _json({});
      })(request);
    })
    ..post('/api/app-session', (Request request) async {
      final body = _decodeObject(await _readBody(request));
      return _json({
        'token': await service.finishAppSignIn(
          '${body['code']}',
          '${body['verifier']}',
        ),
      });
    })
    ..post(
      '/api/sign-out',
      signedIn((request, _) async {
        await service.signOut(_sessionToken(request)!);
        return _signedOut(cookie(_sessionCookie, '', Duration.zero));
      }),
    )
    ..delete(
      '/api/account',
      signedIn((_, user) async {
        await service.deleteAccount(user);
        return _signedOut(cookie(_sessionCookie, '', Duration.zero));
      }),
    );

  Handler handler = router.call;
  if (config.webDir case final dir?) {
    final files = createStaticHandler(dir, defaultDocument: 'index.html');
    handler = Cascade().add(router.call).add(files).handler;
  }
  return const Pipeline()
      .addMiddleware(_securityHeaders)
      .addMiddleware(_answerErrors)
      .addMiddleware(_blockOtherSites)
      .addHandler(handler);
}

Response _notFound(Request request) => Response.notFound('Not found');

Response _json(Map<String, dynamic> body, {int status = 200}) => Response(
  status,
  body: jsonEncode(body),
  headers: {'content-type': 'application/json', 'cache-control': 'no-store'},
);

Response _signedOut(String clearedCookie) =>
    _json({}).change(headers: {'set-cookie': clearedCookie});

/// Sends the browser back to the Android app. The button is for browsers that
/// only open an app after a tap.
Response _openApp(Map<String, String> query) {
  final link = const HtmlEscape(HtmlEscapeMode.attribute).convert(
    Uri(
      scheme: 'spotters',
      host: 'signed-in',
      queryParameters: query,
    ).toString(),
  );
  return Response.ok(
    '<!doctype html><html lang="en"><head><title>Gym Partners</title>'
    '<meta name="viewport" content="width=device-width">'
    '<meta http-equiv="refresh" content="0;url=$link">'
    '<style>body{background:#000;color:#fff;font:17px system-ui;'
    'margin:96px 20px;text-align:center}a{display:block;background:#008bff;'
    'color:#fff;padding:14px;border-radius:8px;text-decoration:none;'
    'margin-top:24px}</style></head>'
    '<body>Going back to Gym Partners<a href="$link">Open Gym Partners</a></body>'
    '</html>',
    headers: {
      'content-type': 'text/html; charset=utf-8',
      'cache-control': 'no-store',
    },
  );
}

/// The phone apps and their widgets send a header. Browsers send a cookie.
String? _sessionToken(Request request) {
  final header = request.headers['authorization'] ?? '';
  return header.startsWith('Bearer ')
      ? header.substring(7)
      : _cookies(request)[_sessionCookie];
}

Map<String, String> _cookies(Request request) {
  final cookies = <String, String>{};
  for (final part in (request.headers['cookie'] ?? '').split(';')) {
    final split = part.indexOf('=');
    if (split > 0) {
      cookies[part.substring(0, split).trim()] = part.substring(split + 1);
    }
  }
  return cookies;
}

Future<List<int>> _readBody(Request request) async {
  final body = BytesBuilder(copy: false);
  await for (final chunk in request.read()) {
    body.add(chunk);
    if (body.length > _maxBody) throw Refused(413, 'That is too much data.');
  }
  return body.takeBytes();
}

Map<String, dynamic> _decodeObject(List<int> body) {
  try {
    if (jsonDecode(utf8.decode(body)) case final Map<String, dynamic> json) {
      return json;
    }
  } on FormatException {
    // Falls through to the same answer as any other unusable body.
  }
  throw Refused(400, 'Expected a JSON object.');
}

Handler _answerErrors(Handler inner) => (request) async {
  try {
    return await inner(request);
  } on Refused catch (refused) {
    return _json({'error': refused.message}, status: refused.status);
  } catch (error, stack) {
    print('${request.method} /${request.url.path} failed: $error\n$stack');
    return _json({
      'error': 'Something went wrong on our side. Try again.',
    }, status: 500);
  }
};

/// Browsers only let another site send this header if we allow it, and we
/// don't. So other sites can't act with someone's session cookie.
Handler _blockOtherSites(Handler inner) => (request) {
  final changes = !const {'GET', 'HEAD'}.contains(request.method);
  if (changes &&
      request.url.path.startsWith('api/') &&
      request.headers['x-app'] == null) {
    throw Refused(403, 'This request did not come from the app.');
  }
  return inner(request);
};

Handler _securityHeaders(Handler inner) => (request) async {
  final response = await inner(request);
  return response.change(
    headers: {
      // Flutter compiles its renderer from WebAssembly, and downloads fonts for
      // scripts the bundled font lacks (names can be in any language).
      'content-security-policy':
          "default-src 'self'; "
          "script-src 'self' 'wasm-unsafe-eval'; "
          "style-src 'self' 'unsafe-inline'; "
          "img-src 'self' data: blob:; "
          "connect-src 'self' https://fonts.gstatic.com; "
          "font-src 'self' https://fonts.gstatic.com; "
          "frame-ancestors 'none'",
      'x-content-type-options': 'nosniff',
      'referrer-policy': 'same-origin',
    },
  );
};
