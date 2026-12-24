import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:spotters/api.dart';
import 'package:spotters/main.dart';
import 'package:spotters/pair_view.dart';
import 'package:spotters/phone.dart';

/// Seven days with the first [trained] of them trained.
Map<String, dynamic> person(int? goal, int trained) => {
  'goal': goal,
  'days': [for (var i = 0; i < 7; i++) i < trained],
};

Map<String, dynamic> pair(
  List<(int, int)> me,
  List<(int, int)> partner, {
  List<String>? statuses,
  bool needsReconnect = false,
}) => {
  'id': 1,
  'partner': 'sam',
  'partnerNeedsReconnect': needsReconnect,
  'streak': 4,
  'best': 6,
  'weeks': [
    for (var i = 0; i < me.length; i++)
      {
        'monday': '2026-12-${(7 + 7 * i).toString().padLeft(2, '0')}',
        'status': statuses?[i] ?? 'open',
        'me': person(me[i].$1, me[i].$2),
        'partner': person(partner[i].$1, partner[i].$2),
      },
  ],
};

Map<String, dynamic> homeJson({
  int? goal = 3,
  String today = '2026-12-09',
  List<Object> pairs = const [],
  bool needsReconnect = false,
}) => {
  'username': 'alex',
  'needsReconnect': needsReconnect,
  'upToDate': true,
  'today': today,
  'thisWeek': person(goal, 1),
  'nextGoal': goal,
  'pairs': pairs,
};

void main() {
  late List<String> requests;
  late List<String> opened;

  Future<void> start(
    WidgetTester tester, {
    Map<String, dynamic>? home,
    String query = '',
  }) async {
    requests = [];
    opened = [];
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = MockClient((request) async {
      requests.add('${request.method} ${request.url.path} ${request.body}');
      final (status, body) = switch (request.url.path) {
        '/api/invites/abc' => (200, {'from': 'sam'}),
        '/api/invites' => (200, {'url': 'https://app.test/invite/new'}),
        _ when home == null => (401, {'error': 'Connect with Hevy first.'}),
        '/api/home' => (200, home),
        _ => (200, <String, dynamic>{}),
      };
      return http.Response(jsonEncode(body), status);
    });
    final uri = Uri.parse('https://app.test/$query');
    await tester.pumpWidget(
      App(
        api: Api(client, uri),
        startUri: uri,
        timeZone: () async => 'Europe/London',
        open: opened.add,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('signed out: connects and keeps the invite', (tester) async {
    await start(tester, query: '?invite=abc');
    expect(find.textContaining('sam wants to keep'), findsOneWidget);
    await tester.tap(find.text('Connect with Hevy'));
    expect(opened, ['/auth/login?invite=abc']);
  });

  testWidgets('leads to the privacy notice before connecting', (tester) async {
    await start(tester);
    await tester.scrollUntilVisible(find.text('How we handle your data'), 100);
    await tester.tap(find.text('How we handle your data'));
    expect(opened, ['/privacy']);
  });

  testWidgets('says so when Hevy did not connect', (tester) async {
    await start(tester, query: '?signin=failed');
    expect(find.textContaining('Hevy didn\'t connect'), findsOneWidget);
  });

  testWidgets('asks for a goal first', (tester) async {
    await start(tester, home: homeJson(goal: null));
    await tester.tap(find.text('5'));
    await tester.tap(find.text('Save goal'));
    await tester.pumpAndSettle();
    expect(requests, contains('PUT /api/goal {"days":5}'));
  });

  testWidgets('accepts an invite', (tester) async {
    await start(tester, home: homeJson(), query: '?invite=abc');
    await tester.tap(find.text('Start the streak'));
    await tester.pumpAndSettle();
    expect(requests.last, startsWith('POST /api/invites/abc/accept'));
    expect(opened, ['/']);
  });

  testWidgets('leads to the phone apps', (tester) async {
    await start(tester, home: homeJson());
    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get the home screen widget'));
    await tester.pumpAndSettle();
    expect(opened, ['/get']);
  });

  testWidgets('shows a link to send', (tester) async {
    await start(tester, home: homeJson());
    await tester.scrollUntilVisible(find.text('Invite a partner'), 100);
    await tester.tap(find.text('Invite a partner'));
    await tester.pumpAndSettle();
    expect(find.text('https://app.test/invite/new'), findsOneWidget);
  });

  testWidgets('ends a pair only after asking', (tester) async {
    await start(
      tester,
      home: homeJson(
        pairs: [
          pair([(3, 1)], [(2, 1)]),
        ],
      ),
    );
    await tester.tap(find.text('4 week streak'));
    await tester.pumpAndSettle();
    expect(find.text('This is your first week together.'), findsOneWidget);
    await tester.tap(find.text('Stop training with sam'));
    await tester.pumpAndSettle();
    expect(requests.where((r) => r.startsWith('DELETE')), isEmpty);
    await tester.tap(find.text('Stop and delete'));
    await tester.pumpAndSettle();
    expect(requests, contains('DELETE /api/pairs/1 '));
  });

  testWidgets('offers to reconnect', (tester) async {
    await start(tester, home: homeJson(needsReconnect: true));
    await tester.tap(find.text('Connect again'));
    expect(opened, ['/auth/login']);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(
      tester,
      home: homeJson(
        pairs: [
          pair([(7, 7)], [(7, 3)]),
        ],
      ),
    );
    tester.view.physicalSize = const Size(320, 640);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('week message', () {
    final wednesday = DateTime.utc(2026, 12, 9);
    String message(Map<String, dynamic> json, [DateTime? day]) {
      final today = day ?? wednesday;
      final monday = today.subtract(Duration(days: today.weekday - 1));
      return weekMessage(Pair.fromJson(json, monday), today);
    }

    test('says who still has to train', () {
      expect(
        message(pair([(3, 1)], [(2, 1)])),
        'By Sunday, you need 2 more days and sam needs 1 more day.',
      );
      expect(
        message(pair([(3, 3)], [(2, 1)])),
        'You\'re done. sam needs 1 more day by Sunday.',
      );
      expect(
        message(pair([(3, 3)], [(2, 2)])),
        'You both made it. This week counts.',
      );
    });

    test('mentions last week while it can still be saved', () {
      final json = pair([(3, 2), (3, 0)], [(2, 2), (2, 0)]);
      expect(
        message(json, DateTime.utc(2026, 12, 14)),
        startsWith('You are short for last week.'),
      );
      expect(
        message(json, DateTime.utc(2026, 12, 15)),
        startsWith('By Sunday'),
      );
    });

    test('ignores a week that only started for a partner further east', () {
      final json = pair([(3, 3), (3, 0)], [(2, 1), (2, 1)]);
      expect(
        message(json, DateTime.utc(2026, 12, 13)),
        'You\'re done. sam needs 1 more day by Sunday.',
      );
    });
  });

  group('on a phone', () {
    late Map<String, Object?> saved;
    late List<String> calls;
    const channel = MethodChannel('spotters');

    Future<void> startPhone(
      WidgetTester tester, {
      String? token,
      String? link,
    }) async {
      saved = {'token': token, 'verifier': 'secret'};
      calls = [];
      opened = [];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        final arguments = call.arguments as Map?;
        final key = arguments?['key'] as String?;
        switch (call.method) {
          case 'read':
            return saved[key];
          case 'write':
            saved[key!] = arguments!['value'];
          case 'takeLink':
            return link;
          case 'canAddWidget':
            return true;
          case 'signIn':
            return 'spotters://signed-in?code=c1';
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final client = MockClient((request) async {
        final (status, body) = switch (request.url.path) {
          '/api/app-session'
              when request.body == '{"code":"c1","verifier":"secret"}' =>
            (200, {'token': 't1'}),
          '/api/app-session' => (400, {'error': 'Sign in again.'}),
          _ when request.headers['authorization'] != 'Bearer t1' => (
            401,
            {'error': 'Connect with Hevy first.'},
          ),
          '/api/invites' => (200, {'url': 'https://app.test/invite/new'}),
          '/api/home' => (
            200,
            homeJson(
              pairs: [
                pair([(3, 1)], [(2, 1)]),
              ],
            ),
          ),
          _ => (200, <String, dynamic>{}),
        };
        return http.Response(jsonEncode(body), status);
      });
      final server = Uri.parse('https://app.test');
      await tester.pumpWidget(
        App(
          api: Api(client, server),
          startUri: server,
          phone: const Phone('https://app.test'),
          timeZone: () async => 'Europe/London',
          open: opened.add,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('signs in through the browser with a secret', (tester) async {
      await startPhone(tester);
      await tester.tap(find.text('Connect with Hevy'));
      await tester.pumpAndSettle();
      expect(opened.single, matches(r'^/auth/login\?app=[0-9a-f]{64}$'));
      expect(opened.single, isNot(contains(saved['verifier'])));
    });

    testWidgets('finishes signing in from the link', (tester) async {
      await startPhone(tester, link: 'spotters://signed-in?code=c1');
      expect(saved['token'], 't1');
      expect(saved['verifier'], isNull);
      expect(find.text('Partners'), findsOneWidget);
      expect(calls, contains('updateWidget'));
    });

    testWidgets('says so when signing in failed', (tester) async {
      await startPhone(tester, link: 'spotters://signed-in?failed=1');
      expect(find.textContaining('Hevy didn\'t connect'), findsOneWidget);
    });

    testWidgets('opens what was tapped on the widget', (tester) async {
      await startPhone(tester, token: 't1', link: 'spotters://pair/1');
      expect(find.text('Stop training with sam'), findsOneWidget);

      // Once more, with the app already open.
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(
          const MethodCall('link', 'spotters://invite'),
        ),
        null,
      );
      await tester.pumpAndSettle();
      expect(find.text('Stop training with sam'), findsNothing);
      expect(find.text('Send this link to your partner'), findsOneWidget);
    });

    testWidgets('ignores a widget link when signed out', (tester) async {
      await startPhone(tester, link: 'spotters://pair/1');
      expect(find.text('Connect with Hevy'), findsOneWidget);
    });

    testWidgets('offers the widget', (tester) async {
      await startPhone(tester, token: 't1');
      await tester.tap(find.text('Add the widget'));
      expect(calls, contains('addWidget'));
    });

    testWidgets('on an iPhone, signs in on a sheet', (tester) async {
      await startPhone(tester);
      await tester.tap(find.text('Connect with Hevy'));
      await tester.pump();
      expect(calls, contains('signIn'));
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('on an iPhone, explains how to add the widget', (tester) async {
      await startPhone(tester, token: 't1');
      expect(find.textContaining('tap Edit, then Add Widget'), findsOneWidget);
      expect(find.text('Add the widget'), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('signing out clears the phone', (tester) async {
      await startPhone(tester, token: 't1');
      await tester.tap(find.byTooltip('Account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(saved['token'], isNull);
      expect(find.text('Connect with Hevy'), findsOneWidget);
    });
  });
}
