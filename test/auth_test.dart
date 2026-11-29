import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subhub/auth/auth_service.dart';
import 'package:subhub/auth/password_hasher.dart';
import 'package:subhub/auth/user_account.dart';

String hex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

/// A fresh device with one admin signed in.
Future<AuthService> withAdmin() async {
  SharedPreferences.setMockInitialValues({});
  final auth = AuthService();
  await auth.load();
  await auth.createFirstAdmin('Admin@Example.com', 'adminpass1');
  return auth;
}

void main() {
  group('PBKDF2-HMAC-SHA256 matches the published test vectors', () {
    // RFC 7914 §11 / widely used PBKDF2-SHA256 vectors.
    test('1 iteration', () {
      expect(
        hex(
          PasswordHasher.pbkdf2(
            utf8.encode('password'),
            utf8.encode('salt'),
            1,
          ),
        ),
        '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b',
      );
    });
    test('2 iterations', () {
      expect(
        hex(
          PasswordHasher.pbkdf2(
            utf8.encode('password'),
            utf8.encode('salt'),
            2,
          ),
        ),
        'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43',
      );
    });
    test('4096 iterations', () {
      expect(
        hex(
          PasswordHasher.pbkdf2(
            utf8.encode('password'),
            utf8.encode('salt'),
            4096,
          ),
        ),
        'c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a',
      );
    });
  });

  test('a new device needs setup and has nobody signed in', () async {
    SharedPreferences.setMockInitialValues({});
    final auth = AuthService();
    await auth.load();
    expect(auth.needsSetup, isTrue);
    expect(auth.currentUser, isNull);
  });

  test('setup creates a signed-in admin; password is not stored', () async {
    final auth = await withAdmin();
    expect(auth.needsSetup, isFalse);
    expect(auth.currentUser!.email, 'admin@example.com');
    expect(auth.currentUser!.role, Role.admin);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('subhub.users'), isNot(contains('adminpass1')));
  });

  test('setup cannot run twice', () async {
    final auth = await withAdmin();
    expect(
      () => auth.createFirstAdmin('other@example.com', 'whatever1'),
      throwsA(isA<AuthException>()),
    );
  });

  test(
    'login: right password works, wrong one gives one vague error',
    () async {
      final auth = await withAdmin();
      await auth.logout();
      expect(auth.currentUser, isNull);

      await expectLater(
        auth.login('admin@example.com', 'nope-nope'),
        throwsA(predicate((e) => '$e' == 'Wrong email or password')),
      );
      await expectLater(
        auth.login('nobody@example.com', 'adminpass1'),
        throwsA(predicate((e) => '$e' == 'Wrong email or password')),
      );

      await auth.login('  ADMIN@example.com ', 'adminpass1');
      expect(auth.currentUser!.email, 'admin@example.com');
    },
  );

  test('the session survives an app restart', () async {
    await withAdmin();
    final again = AuthService();
    await again.load();
    expect(again.currentUser?.email, 'admin@example.com');
  });

  test('admin adds a member who must change the temporary password', () async {
    final auth = await withAdmin();
    await auth.addUser('dev@example.com', 'temp-pass-1', Role.member);
    await auth.logout();

    await auth.login('dev@example.com', 'temp-pass-1');
    expect(auth.currentUser!.role, Role.member);
    expect(auth.currentUser!.mustChangePassword, isTrue);

    await auth.changePassword('temp-pass-1', 'my-own-pass');
    expect(auth.currentUser!.mustChangePassword, isFalse);

    await auth.logout();
    await expectLater(
      auth.login('dev@example.com', 'temp-pass-1'),
      throwsA(isA<AuthException>()),
    );
    await auth.login('dev@example.com', 'my-own-pass');
  });

  test('members cannot manage users', () async {
    final auth = await withAdmin();
    await auth.addUser('dev@example.com', 'temp-pass-1', Role.member);
    await auth.logout();
    await auth.login('dev@example.com', 'temp-pass-1');

    for (final attempt in <Future<void> Function()>[
      () => auth.addUser('x@example.com', 'temp-pass-1', Role.admin),
      () => auth.setRole('dev@example.com', Role.admin),
      () => auth.resetPassword('admin@example.com', 'hijacked1'),
      () => auth.deleteUser('admin@example.com'),
    ]) {
      await expectLater(
        attempt(),
        throwsA(predicate((e) => '$e' == 'Only admins can do that')),
      );
    }
  });

  test('there is always at least one admin', () async {
    final auth = await withAdmin();
    await expectLater(
      auth.setRole('admin@example.com', Role.member),
      throwsA(isA<AuthException>()),
    );
    await auth.addUser('lead@example.com', 'temp-pass-1', Role.admin);
    // With a second admin, the first may step down.
    await auth.setRole('admin@example.com', Role.member);
    expect(auth.currentUser!.role, Role.member);
  });

  test(
    'admin cannot delete themselves; duplicate emails are refused',
    () async {
      final auth = await withAdmin();
      await expectLater(
        auth.deleteUser('admin@example.com'),
        throwsA(isA<AuthException>()),
      );
      await expectLater(
        auth.addUser('ADMIN@example.com', 'temp-pass-1', Role.member),
        throwsA(isA<AuthException>()),
      );
    },
  );

  test('short passwords and bad emails are refused', () async {
    final auth = await withAdmin();
    await expectLater(
      auth.addUser('dev@example.com', 'short', Role.member),
      throwsA(isA<AuthException>()),
    );
    await expectLater(
      auth.addUser('not-an-email', 'long-enough-1', Role.member),
      throwsA(isA<AuthException>()),
    );
  });
}
