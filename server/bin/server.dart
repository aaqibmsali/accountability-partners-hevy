import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:spotters_server/server.dart';
import 'package:timezone/data/latest_all.dart';

Future<void> main() async {
  final Config config;
  try {
    config = Config.fromEnvironment(Platform.environment);
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    exit(1);
  }

  initializeTimeZones();
  final store = Store(Pool.withUrl(config.databaseUrl));
  await store.createTables();

  final hevy = HevyClient(config, http.Client());
  final service = Service(
    store: store,
    hevy: hevy,
    cipher: TokenCipher(config.tokenKey),
  );
  final app = buildApp(config, service, hevy);
  final server = await io.serve(app, InternetAddress.anyIPv4, config.port);
  print('Listening on port ${server.port}, open ${config.appUrl}');

  Future<void> check() => service.checkConnections().catchError((Object error) {
    print('Checking connections failed: $error');
  });
  unawaited(check());
  final checks = Timer.periodic(const Duration(hours: 6), (_) => check());

  // Hosts stop containers with SIGTERM.
  ProcessSignal.sigterm.watch().first.then((_) async {
    checks.cancel();
    await server.close();
    await store.close();
    exit(0);
  });
}
