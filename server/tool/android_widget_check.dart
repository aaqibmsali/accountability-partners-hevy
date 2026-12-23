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
  await _shell('input keyevent KEYCODE_HOME');
  await _find('sam');
  await _find('Train 1 more day.*');
  await _pause(4);
  await _screenshot('widget');
});

Future<void> _useWidget(Story story) async {
  await _record('partner-trains', () async {
    await _pause(2);
    await story.samTrains();
    await _tap('Check for new workouts');
    await _find('2/2');
    await _pause(4);
  });
  await _screenshot('partner-done');

  await _record('both-done', () async {
    await _pause(2);
    await story.alexTrains();
    await _tap('Check for new workouts');
    await _find('3/3');
    await _find('5');
    await _find('You both made it this week');
    await _pause(4);
  });
  await _screenshot('both-done');

  await story.alexIsLate();
  await _record('urgent', () async {
    await _pause(2);
    await _tap('Check for new workouts');
    await _find('Train today to keep the streak');
    await _pause(4);
  });
  await _screenshot('urgent');

  await _record('open', () async {
    await _pause(1);
    await _tap('Train today to keep the streak');
    await _find('Partners');
    await _pause(2);
    await _tap('.*sam.*');
    await _pause(4);
  });
  await _screenshot('app');
  await _shell('input keyevent KEYCODE_HOME');

  final jobs = await _shell('dumpsys jobscheduler');
  if (!jobs.contains(_app)) throw 'The widget has no background updates.';
}

/// Drags the widget's right edge until only the small layout fits.
Future<void> _makeSmall() async {
  final streak = await _find('week streak');
  final (x, y) = streak.center;
  await _shell('input swipe $x $y $x $y 1500');
  await _pause(2);
  await _screenshot('resize');
  final size = RegExp(r'(\d+)x(\d+)').firstMatch(await _shell('wm size'))!;
  final width = int.parse(size[1]!);
  final reminder = await _find('Train today to keep the streak');
  final middle = (streak.center.$2 + reminder.center.$2) ~/ 2;
  await _shell('input swipe ${width - 45} $middle ${width ~/ 2} $middle 1500');
  await _pause(1);
  await _shell('input keyevent KEYCODE_HOME');
  await _pause(1);
  await _screenshot('small');
}

/// The widget is still small here. A new one shows everyone's days.
Future<void> _addPartners(Story story) async {
  await story.twoMoreJoin();
  await _shell('am start -n $_app/.MainActivity');
  await _pause(2);
  if (!(await _screen()).contains('Account')) {
    await _shell('input keyevent KEYCODE_BACK');
  }
  await _tap('Check for new workouts');
  await _find('.*max.*');
  await _screenshot('app-partners');
  await _shell('input keyevent KEYCODE_HOME');
  await _find('max');
  await _screenshot('small-partners');

  // Back to the full width.
  final (x, y) = (await _find('max')).center;
  await _shell('input swipe $x $y $x $y 1500');
  await _pause(2);
  final size = RegExp(r'(\d+)x(\d+)').firstMatch(await _shell('wm size'))!;
  final width = int.parse(size[1]!);
  await _shell('input swipe ${width ~/ 2 - 45} $y ${width - 45} $y 1500');
  await _pause(1);
  await _shell('input keyevent KEYCODE_HOME');
  await _pause(1);
  await _screenshot('partners');
}

Future<void> _signOut() async {
  await _shell('am start -n $_app/.MainActivity');
  await _pause(2);
  if (!(await _screen()).contains('Account')) {
    await _shell('input keyevent KEYCODE_BACK');
  }
  await _tap('Account');
  await _tap('Sign out');
  await _find('Connect with Hevy');
  await _shell('input keyevent KEYCODE_HOME');
  await _find('Open Spotters to connect Hevy');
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
