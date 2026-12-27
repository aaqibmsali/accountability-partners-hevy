/// Tries the Android app and its home screen widget on a running emulator, with
/// made-up people. The server must be running, and the app installed.
///
///     dart run tool/android_widget_check.dart OUTPUT_DIR
library;

import 'dart:convert';
import 'dart:io';

import 'story.dart';

const _app = 'com.aaqibsali.spotters';
late final String _output;

Future<void> main(List<String> arguments) async {
  _output = arguments.single;
  Directory(_output).createSync(recursive: true);

  final story = await Story.start();
  try {
    await _signInAndPair(story);
    await _addWidget();
    await _useWidget(story);
    await _makeSmall();
    await _addPartners(story);
    await _makeLarge();
    await _signOut();
  } catch (_) {
    await _screenshot('failed');
    File('$_output/failed.xml').writeAsStringSync(await _screen());
    File('$_output/app.log').writeAsStringSync(
      await _adb([
        'logcat',
        '-d',
        '-s',
        'flutter',
        'AndroidRuntime:E',
        'AppWidgetHostView',
        'WM-WorkerWrapper',
      ]),
    );
    rethrow;
  } finally {
    await story.close();
  }
  print('The app and its widget work.');
}

Future<void> _signInAndPair(Story story) async {
  await _adb(['reverse', 'tcp:8080', 'tcp:8080']);
  await _adb(['reverse', 'tcp:9090', 'tcp:9090']);
  // A slow emulator can say that its own launcher isn't responding, on top of
  // everything else.
  await _shell('settings put global hide_error_dialogs 1');
  // Skips Chrome's welcome pages.
  await _shell(
    "echo 'chrome --disable-fre --no-default-browser-check --no-first-run' "
    '> /data/local/tmp/chrome-command-line',
  );
  await _shell('am set-debug-app --persistent com.android.chrome');
  await _shell(
    'pm grant com.android.chrome android.permission.POST_NOTIFICATIONS',
  );
  await _shell('am start -n $_app/.MainActivity');
  await _tap('Connect with Hevy');
  await _tap('alex');
  await _tap('3( days)?');
  await _tap('Save goal');
  await _tap('Invite a partner');
  await _find('http://localhost:8080/invite/.*');
  await _screenshot('invite');

  await story.samJoins();
  await _tap('Close');
  await _tap('Check for new workouts');
  await _find('Add the widget');
}

Future<void> _addWidget() => _record('add', () async {
  await _pause(1);
  await _tap('Add the widget');
  await _tap('Add( automatically| to home screen)?');
  await _pause(1);
  await _goHome();
  await _find('2 of 3 days, .*sam, 4 week streak.*');
  await _pause(4);
  await _screenshot('widget');
});

Future<void> _useWidget(Story story) async {
  await story.samTrains();
  await _record('partner-trains', () async {
    await _updateWidget();
    // On a Sunday the second one is true too.
    await _find('.*(They\'re done. Your turn|You have no rest days left)');
    await _pause(3);
  });
  await _screenshot('partner-done');

  await story.alexTrains();
  await _record('both-done', () async {
    await _updateWidget();
    await _find('3 of 3 days, .*sam, 5 week streak, Both done this week');
    await _pause(3);
  });
  await _screenshot('both-done');

  await story.alexIsLate();
  await _record('urgent', () async {
    await _updateWidget();
    await _find('.*sam, 4 week streak, You have no rest days left');
    await _pause(3);
  });
  await _screenshot('urgent');

  await _record('open', () async {
    await _pause(1);
    await _tap('.*You have no rest days left');
    await _find('Partners');
    await _pause(2);
    await _tap('.*sam.*');
    await _pause(3);
  });
  await _screenshot('app');
  await _goHome();

  final jobs = await _shell('dumpsys jobscheduler');
  if (!jobs.contains(_app)) throw 'The widget has no background updates.';
}

/// Opening the app is the quickest way to give the widget the latest news.
Future<void> _updateWidget() async {
  await _openApp();
  await _tap('Check for new workouts');
  await _pause(2);
  await _goHome();
}

/// Goes to the home screen page with the widget. A busy emulator can restart its
/// launcher, which then shows its first page.
Future<void> _goHome() async {
  await _shell('input keyevent KEYCODE_HOME');
  await _pause(1);
  if ((await _screen()).contains('text="YouTube"')) {
    await _shell('input swipe 900 1000 150 1000 200');
    await _pause(1);
  }
}

Future<void> _openApp() async {
  await _shell('am start -n $_app/.MainActivity');
  // It opens where it was left, which can be a partner's page.
  final page = await _find('Account|Back');
  if (page.text != 'Account') await _shell('input keyevent KEYCODE_BACK');
  await _find('Account');
}

/// Holds the widget, and then drags one of its edges.
Future<void> _resize(
  String description, {
  (int, int) Function(_Node)? from,
  required (int, int) Function(_Node) to,
}) async {
  final widget = await _find(description);
  final (x, y) = widget.center;
  await _shell('input swipe $x $y $x $y 1500');
  await _pause(2);
  await _screenshot('resize');
  final (fromX, fromY) = (from ?? (w) => (w.right, w.center.$2))(widget);
  final (toX, toY) = to(widget);
  await _shell('input swipe $fromX $fromY $toX $toY 1500');
  await _pause(1);
  await _goHome();
  await _pause(2);
}

/// Narrows the widget until it is the square one, and taps through its faces.
Future<void> _makeSmall() async {
  await _resize(
    '.*You have no rest days left',
    to: (widget) => (widget.center.$1, widget.center.$2),
  );
  await _find('sam, 4 week streak, You have no rest days left');
  await _screenshot('small');
}

Future<void> _addPartners(Story story) async {
  await story.twoMoreJoin();
  await _updateWidget();
  await _find('sam, 4 week streak, [^,]*');
  await _pause(1);
  await _screenshot('small-1');
  await _record('faces', () async {
    await _pause(1);
    for (final (index, face) in [
      '2 of 3 days, .*',
      // The order of the other two depends on the day of the week.
      'sam, (?=.*max, ).*jo, .*',
      '[A-Z][a-z]+, [0-9]+ days?',
      'sam, 4 week streak, [^,]*',
    ].indexed) {
      await _tap('(sam, .*|2 of 3 days, .*|[A-Z][a-z]+, [0-9]+ days?)');
      await _find(face);
      await _pause(1);
      if (index < 3) await _screenshot('small-${index + 2}');
    }
  });

  await _resize(
    'sam, 4 week streak, [^,]*',
    to: (widget) => (widget.right * 2, widget.center.$2),
  );
  await _find('2 of 3 days, .*sam, (?=.*max, new, ).*jo, 2 week streak, .*');
  await _screenshot('partners');
}

/// Makes the widget taller, and opens a partner and an invite from it.
Future<void> _makeLarge() async {
  await _resize(
    '2 of 3 days, .*',
    from: (widget) => (widget.center.$1, widget.bottom),
    to: (widget) =>
        (widget.center.$1, widget.bottom + widget.bottom - widget.top),
  );
  await _find('Invite a friend');
  await _screenshot('large');
  await _tap('jo, 2 week streak, .*');
  await _find('Stop training with jo');
  await _goHome();
  await _tap('Invite a friend');
  await _find('http://localhost:8080/invite/.*');
  await _tap('Close');
}

Future<void> _signOut() async {
  await _openApp();
  await _tap('Account');
  await _tap('Sign out');
  await _find('Connect with Hevy');
  await _goHome();
  await _find('Open Gym Partners to connect Hevy');
  await _screenshot('signed-out');
}

// Driving the emulator.

class _Node {
  _Node(this.text, this.left, this.top, this.right, this.bottom);

  final String text;
  final int left, top, right, bottom;

  (int, int) get center => ((left + right) ~/ 2, (top + bottom) ~/ 2);
}

/// Waits until something on the screen says [pattern].
Future<_Node> _find(String pattern) async {
  final wanted = RegExp('^(?:$pattern)\$', dotAll: true);
  final giveUp = DateTime.now().add(const Duration(seconds: 90));
  while (DateTime.now().isBefore(giveUp)) {
    final screen = await _screen();
    for (final node in RegExp('<node [^>]*>').allMatches(screen)) {
      String value(String name) => const _Unescape().convert(
        RegExp(' $name="([^"]*)"').firstMatch(node[0]!)?[1] ?? '',
      );
      final said = [
        value('text'),
        value('content-desc'),
      ].where(wanted.hasMatch).firstOrNull;
      if (said == null) continue;
      final [left, top, right, bottom] = RegExp(r'\d+')
          .allMatches(value('bounds'))
          .map((number) => int.parse(number[0]!))
          .toList();
      return _Node(said, left, top, right, bottom);
    }
    // The warning can be up before the setting that hides it is on. One about
    // our own app still fails the check.
    final wait = RegExp(
      r'text="(?!Gym Partners)[^"]* isn[^"]*t responding".*'
      r'text="Wait"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',
      dotAll: true,
    ).firstMatch(screen);
    if (wait != null) {
      final [left, top, right, bottom] = [
        for (var i = 1; i <= 4; i++) int.parse(wait[i]!),
      ];
      await _shell('input tap ${(left + right) ~/ 2} ${(top + bottom) ~/ 2}');
    }
    await _pause(1);
  }
  throw 'Not on the screen: $pattern';
}

class _Unescape extends Converter<String, String> {
  const _Unescape();

  @override
  String convert(String input) => input
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&#10;', '\n')
      .replaceAll('&amp;', '&');
}

Future<void> _tap(String pattern) async {
  final (x, y) = (await _find(pattern)).center;
  await _shell('input tap $x $y');
}

/// What is on the screen, or nothing while it is still moving.
Future<String> _screen() async {
  await _shell('rm -f /sdcard/screen.xml; uiautomator dump /sdcard/screen.xml');
  return _shell('cat /sdcard/screen.xml 2>/dev/null');
}

Future<void> _record(String name, Future<void> Function() steps) async {
  final recorder = await Process.start('adb', [
    'shell',
    'screenrecord --bit-rate 12000000 /sdcard/$name.mp4',
  ]);
  try {
    await steps();
  } finally {
    await _shell('pkill -INT screenrecord');
    await recorder.exitCode;
    await _adb(['pull', '/sdcard/$name.mp4', '$_output/$name.mp4']);
  }
}

Future<void> _screenshot(String name) async {
  final result = await Process.run('adb', [
    'exec-out',
    'screencap',
    '-p',
  ], stdoutEncoding: null);
  File('$_output/$name.png').writeAsBytesSync(result.stdout as List<int>);
}

Future<void> _pause(int seconds) => Future.delayed(Duration(seconds: seconds));

Future<String> _shell(String command) => _adb(['shell', command]);

Future<String> _adb(List<String> arguments) async =>
    (await Process.run('adb', arguments, stdoutEncoding: utf8)).stdout
        as String;
