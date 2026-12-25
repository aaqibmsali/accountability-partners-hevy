import 'dart:convert';

/// Settings, read from environment variables. See `.env.example`.
class Config {
  Config({
    required this.appUrl,
    required this.databaseUrl,
    required this.hevyClientId,
    required this.hevyClientSecret,
    required this.tokenKey,
    this.port = 8080,
    this.webDir,
    this.iPhoneAppUrl,
    this.androidAppUrl,
    this.operator,
    this.contactEmail,
    Uri? hevyAuthBase,
    Uri? hevyApiBase,
  }) : hevyAuthBase = hevyAuthBase ?? Uri.parse('https://hevy.com'),
       hevyApiBase = hevyApiBase ?? Uri.parse('https://api.hevyapp.com') {
    if (tokenKey.length != 32) {
      throw const FormatException(
        'TOKEN_KEY must be 32 bytes in base64. '
        'Make one with: openssl rand -base64 32',
      );
    }
  }

  factory Config.fromEnvironment(Map<String, String> env) {
    String need(String name) {
      final value = env[name];
      if (value == null || value.isEmpty) {
        throw FormatException('$name is not set. See server/.env.example.');
      }
      return value;
    }

    String? optional(String name) {
      final value = env[name];
      return value == null || value.isEmpty ? null : value;
    }

    Uri? optionalUri(String name) {
      final value = optional(name);
      return value == null ? null : Uri.parse(value);
    }

    return Config(
      appUrl: Uri.parse(need('APP_URL')),
      databaseUrl: need('DATABASE_URL'),
      hevyClientId: need('HEVY_CLIENT_ID'),
      hevyClientSecret: need('HEVY_CLIENT_SECRET'),
      tokenKey: base64.decode(need('TOKEN_KEY')),
      port: int.parse(env['PORT'] ?? '8080'),
      webDir: env['WEB_DIR'],
      iPhoneAppUrl: optionalUri('IPHONE_APP_URL'),
      androidAppUrl: optionalUri('ANDROID_APP_URL'),
      operator: optional('OPERATOR_NAME'),
      contactEmail: optional('CONTACT_EMAIL'),
      hevyAuthBase: optionalUri('HEVY_AUTH_BASE'),
      hevyApiBase: optionalUri('HEVY_API_BASE'),
    );
  }

  /// Where people open the app, with no trailing slash or path.
  final Uri appUrl;
  final String databaseUrl;
  final String hevyClientId;
  final String hevyClientSecret;

  /// Encrypts Hevy tokens before they are stored.
  final List<int> tokenKey;
  final int port;

  /// The built Flutter web app. Null when `flutter run` serves it instead.
  final String? webDir;

  /// Where the page at `/get` sends people for the phone apps, if they exist.
  final Uri? iPhoneAppUrl;
  final Uri? androidAppUrl;

  /// Who runs the app and how to reach them, for the privacy notice.
  final String? operator;
  final String? contactEmail;
  final Uri hevyAuthBase;
  final Uri hevyApiBase;

  bool get secureCookies => appUrl.scheme == 'https';
  String get redirectUri => appUrl.resolve('/auth/callback').toString();
}
