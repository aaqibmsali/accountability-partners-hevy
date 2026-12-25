/// Tries the iPhone app and its home screen widget on a simulator, with made-up
/// people. The server must be running, and the simulator started.
///
///     dart run tool/ios_widget_check.dart SIMULATOR_ID OUTPUT_DIR
///
/// `app/ios/RunnerUITests` does the tapping. It calls this program for whatever
/// happens outside the phone, and for pictures and recordings.
library;

import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;

import 'story.dart';

Future<void> main(List<String> arguments) async {
  final [simulator, output] = arguments;
  Directory(output).createSync(recursive: true);
  final story = await Story.start();
  Process? recorder;

  Future<void> stopRecording() async {
    recorder?.kill(ProcessSignal.sigint);
    await recorder?.exitCode;
    recorder = null;
  }

  Future<Response> handle(Request request) async {
    switch (request.url.pathSegments) {
      case ['sam-joins']:
        await story.samJoins();
      case ['sam-trains']:
        await story.samTrains();
      case ['alex-trains']:
        await story.alexTrains();
      case ['alex-is-late']:
        await story.alexIsLate();
      case ['two-more-join']:
        await story.twoMoreJoin();
      case ['picture', final name]:
        await Process.run('xcrun', [
          ...['simctl', 'io', simulator, 'screenshot'],
          '$output/$name.png',
        ]);
      case ['record', final name]:
        recorder = await Process.start('xcrun', [
          ...['simctl', 'io', simulator, 'recordVideo', '--codec', 'h264'],
          ...['--force', '$output/$name.mp4'],
        ]);
      case ['stop']:
        await stopRecording();
      default:
        return Response.notFound('');
    }
    return Response.ok('');
  }

  final control = await io.serve(handle, InternetAddress.loopbackIPv4, 9091);
  final test = await Process.start('xcodebuild', [
    'test-without-building',
    ...['-workspace', '../app/ios/Runner.xcworkspace', '-scheme', 'Runner'],
    ...['-destination', 'id=$simulator', '-derivedDataPath', '../build/ios'],
  ], mode: ProcessStartMode.inheritStdio);
  exitCode = await test.exitCode;
  await stopRecording();
  await control.close(force: true);
  await story.close();
}
