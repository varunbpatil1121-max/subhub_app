import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

/// Turns passwords into salted PBKDF2-HMAC-SHA256 hashes, so the password
/// itself is never stored. Slow on purpose: it makes guessing expensive.
class PasswordHasher {
  static const iterations = 60000;

  static String newSalt() {
    final rnd = Random.secure();
    return base64Encode(List<int>.generate(16, (_) => rnd.nextInt(256)));
  }

  /// Runs off the UI thread so the login button doesn't freeze.
  static Future<String> hash(String password, String salt) =>
      compute(_hashIsolate, [password, salt]);

  static Future<bool> verify(
    String password,
    String salt,
    String expected,
  ) async => _constantTimeEquals(await hash(password, salt), expected);

  static String _hashIsolate(List<String> args) => base64Encode(
    pbkdf2(utf8.encode(args[0]), base64Decode(args[1]), iterations),
  );

  /// PBKDF2-HMAC-SHA256 producing one 32-byte block (RFC 8018).
  @visibleForTesting
  static Uint8List pbkdf2(List<int> password, List<int> salt, int rounds) {
    final hmac = Hmac(sha256, password);
    final block = Uint8List(salt.length + 4)
      ..setAll(0, salt)
      ..setAll(salt.length, [0, 0, 0, 1]);
    var u = hmac.convert(block).bytes;
    final out = Uint8List.fromList(u);
    for (var i = 1; i < rounds; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < out.length; j++) {
        out[j] ^= u[j];
      }
    }
    return out;
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
