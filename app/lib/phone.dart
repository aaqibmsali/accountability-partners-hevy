import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import 'api.dart';

/// The Android side of the app: what it saves, signing in through the browser,
/// and the home screen widget. It is not used on the web.
class Phone {
  const Phone(this._server);

  static const _channel = MethodChannel('spotters');

  final String _server;

  /// Restores the sign-in. [onLink] runs when the browser comes back to the app.
  Future<void> start(Api api, ValueChanged<Uri> onLink) async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'link') onLink(Uri.parse(call.arguments as String));
    });
    await _write('server', _server);
    api.token = await _read('token');
    // Android can close the app while the browser is open.
    final link = await _channel.invokeMethod<String>('takeLink');
    if (link != null) onLink(Uri.parse(link));
  }

  /// The address to open in the browser for signing in.
  ///
  /// Another app could catch the link that comes back, so its code only works
  /// together with a secret that stays here.
  Future<String> signInPath() async {
    final random = Random.secure();
    final verifier = base64Url.encode([
      for (var i = 0; i < 32; i++) random.nextInt(256),
    ]);
    await _write('verifier', verifier);
    return '/auth/login?app=${sha256.convert(utf8.encode(verifier))}';
  }

  /// Whether signing in worked.
  Future<bool> finishSignIn(Api api, Uri link) async {
    final code = link.queryParameters['code'];
    final verifier = await _read('verifier');
    if (code == null || verifier == null) return false;
    final token = await api.startSession(code, verifier);
    await _write('verifier', null);
    await _write('home', null);
    await _write('token', token);
    api.token = token;
    return true;
  }

  Future<void> signOut(Api api) async {
    api.token = null;
    await _write('token', null);
    await _write('home', null);
    await updateWidget();
  }

  Future<void> updateWidget() => _channel.invokeMethod('updateWidget');

  /// False when the widget is already there, or the launcher can't be asked.
  Future<bool> canAddWidget() async =>
      await _channel.invokeMethod<bool>('canAddWidget') ?? false;

  /// Asks Android to offer the widget for the home screen.
  Future<void> addWidget() => _channel.invokeMethod('addWidget');

  Future<String?> _read(String key) =>
      _channel.invokeMethod('read', {'key': key});

  Future<void> _write(String key, String? value) =>
      _channel.invokeMethod('write', {'key': key, 'value': value});
}
