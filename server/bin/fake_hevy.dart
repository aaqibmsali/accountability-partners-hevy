import 'dart:io';

import 'package:shelf/shelf_io.dart' as io;
import 'package:spotters_server/fake_hevy.dart';

/// Runs the stand-in for Hevy with a few people who already have workouts.
Future<void> main() async {
  final env = Platform.environment;
  final hevy =
      FakeHevy(
          clientId: env['HEVY_CLIENT_ID'] ?? 'fake-client',
          clientSecret: env['HEVY_CLIENT_SECRET'] ?? 'fake-secret',
        )
        ..webhook = Uri.parse(
          env['WEBHOOK_URL'] ?? 'http://localhost:8080/webhook/hevy',
        );

  final today = DateTime.now().toUtc();
  void add(String name, List<int> daysAgo) {
    hevy.addPerson(name);
    for (final days in daysAgo) {
      final start = today.subtract(Duration(days: days));
      hevy.logWorkout(name, start, saved: start);
    }
  }

  add('alex', [0, 2, 3, 5, 7, 9]);
  add('sam', [1, 4, 6, 8]);
  add('jo', []);

  final port = int.parse(env['PORT'] ?? '9090');
  await io.serve(hevy.handler, InternetAddress.anyIPv4, port);
  print('Fake Hevy on http://localhost:$port');
}
