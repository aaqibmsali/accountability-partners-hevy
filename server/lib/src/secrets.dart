import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' as aes;

final _random = Random.secure();

/// An unguessable, URL-safe string.
String randomToken([int bytes = 32]) => base64Url
    .encode(List.generate(bytes, (_) => _random.nextInt(256)))
    .replaceAll('=', '');

String sha256Hex(String value) => sha256.convert(utf8.encode(value)).toString();

bool constantTimeEquals(String a, String b) {
  if (a.length != b.length) return false;
  var difference = 0;
  for (var i = 0; i < a.length; i++) {
    difference |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return difference == 0;
}

/// Checks Hevy's webhook signature: "sha256=" and the hex HMAC of the raw body.
bool validWebhookSignature(List<int> body, String? header, String secret) {
  if (header == null) return false;
  final expected = 'sha256=${Hmac(sha256, utf8.encode(secret)).convert(body)}';
  return constantTimeEquals(expected, header);
}

/// AES-256-GCM, so a leaked database does not leak access to Hevy accounts.
class TokenCipher {
  TokenCipher(List<int> key) : _key = aes.SecretKey(key);

  static final _algorithm = aes.AesGcm.with256bits();
  final aes.SecretKey _key;

  Future<String> encrypt(String text) async {
    final box = await _algorithm.encrypt(utf8.encode(text), secretKey: _key);
    return base64.encode(box.concatenation());
  }

  Future<String> decrypt(String stored) async {
    final box = aes.SecretBox.fromConcatenation(
      base64.decode(stored),
      nonceLength: _algorithm.nonceLength,
      macLength: _algorithm.macAlgorithm.macLength,
    );
    return utf8.decode(await _algorithm.decrypt(box, secretKey: _key));
  }
}
