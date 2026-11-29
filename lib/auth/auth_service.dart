import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'password_hasher.dart';
import 'user_account.dart';

/// A problem the person can fix, with a message fit to show them.
class AuthException implements Exception {
  final String message;
  const AuthException(this.message);
  @override
  String toString() => message;
}

/// Accounts and the signed-in session, stored on this device only.
///
/// Rules:
/// - The first account is created through setup and is always an admin.
/// - After that only admins create accounts; there is no public sign-up.
/// - There is always at least one admin.
class AuthService extends ChangeNotifier {
  static const _usersKey = 'subhub.users';
  static const _sessionKey = 'subhub.session';
  static const minPasswordLength = 8;

  List<UserAccount> _users = [];
  UserAccount? _current;
  bool _loaded = false;

  bool get isLoaded => _loaded;
  bool get needsSetup => _users.isEmpty;
  UserAccount? get currentUser => _current;
  List<UserAccount> get users => List.unmodifiable(_users);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_usersKey);
    _users = raw == null
        ? []
        : (jsonDecode(raw) as List<dynamic>)
              .map((e) => UserAccount.fromJson(e as Map<String, dynamic>))
              .toList();
    final session = prefs.getString(_sessionKey);
    _current = _users.where((u) => u.email == session).firstOrNull;
    _loaded = true;
    notifyListeners();
  }

  // ---- Checks shared by every form -------------------------------------

  static String normalizeEmail(String email) => email.trim().toLowerCase();

  static String? validateEmail(String? email) {
    final e = normalizeEmail(email ?? '');
    if (e.isEmpty) return 'Enter an email';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e)) {
      return "That doesn't look like an email";
    }
    return null;
  }

  static String? validatePassword(String? password) {
    final p = password ?? '';
    if (p.length < minPasswordLength) {
      return 'Use at least $minPasswordLength characters';
    }
    return null;
  }

  // ---- Session ----------------------------------------------------------

  /// First run only: creates the admin account and signs them in.
  Future<void> createFirstAdmin(String email, String password) async {
    if (!needsSetup) throw const AuthException('Setup is already done');
    final user = await _newAccount(
      email,
      password,
      Role.admin,
      mustChangePassword: false,
    );
    _users = [user];
    await _saveUsers();
    await _setSession(user);
  }

  Future<void> login(String email, String password) async {
    final e = normalizeEmail(email);
    final user = _users.where((u) => u.email == e).firstOrNull;
    // Same message either way, so the form doesn't reveal which emails exist.
    const wrong = AuthException('Wrong email or password');
    if (user == null) {
      // Spend the same time as a real check so timing doesn't leak it either.
      await PasswordHasher.hash(password, PasswordHasher.newSalt());
      throw wrong;
    }
    if (!await PasswordHasher.verify(password, user.salt, user.passwordHash)) {
      throw wrong;
    }
    await _setSession(user);
  }

  Future<void> logout() async {
    _current = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
    notifyListeners();
  }

  /// The signed-in person changes their own password.
  Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    final me = _requireUser();
    if (!await PasswordHasher.verify(
      currentPassword,
      me.salt,
      me.passwordHash,
    )) {
      throw const AuthException('Current password is wrong');
    }
    if (currentPassword == newPassword) {
      throw const AuthException('Pick a password different from the old one');
    }
    await _replace(await _withPassword(me, newPassword, mustChange: false));
  }

  // ---- Admin: manage people ----------------------------------------------

  Future<void> addUser(String email, String tempPassword, Role role) async {
    _requireAdmin();
    final e = normalizeEmail(email);
    if (_users.any((u) => u.email == e)) {
      throw const AuthException('Someone already uses that email');
    }
    final user = await _newAccount(
      e,
      tempPassword,
      role,
      mustChangePassword: true,
    );
    _users = [..._users, user];
    await _saveUsers();
    notifyListeners();
  }

  Future<void> setRole(String email, Role role) async {
    _requireAdmin();
    final user = _find(email);
    if (user.role == role) return;
    if (user.isAdmin && _adminCount == 1) {
      throw const AuthException('SubHub needs at least one admin');
    }
    await _replace(user.copyWith(role: role));
  }

  Future<void> resetPassword(String email, String tempPassword) async {
    _requireAdmin();
    final user = _find(email);
    await _replace(await _withPassword(user, tempPassword, mustChange: true));
  }

  Future<void> deleteUser(String email) async {
    final me = _requireAdmin();
    final user = _find(email);
    if (user.email == me.email) {
      throw const AuthException("You can't delete your own account");
    }
    if (user.isAdmin && _adminCount == 1) {
      throw const AuthException('SubHub needs at least one admin');
    }
    _users = _users.where((u) => u.email != user.email).toList();
    await _saveUsers();
    notifyListeners();
  }

  // ---- Internals ----------------------------------------------------------

  int get _adminCount => _users.where((u) => u.isAdmin).length;

  UserAccount _requireUser() =>
      _current ?? (throw const AuthException('Please log in again'));

  UserAccount _requireAdmin() {
    final me = _requireUser();
    if (!me.isAdmin) throw const AuthException('Only admins can do that');
    return me;
  }

  UserAccount _find(String email) {
    final e = normalizeEmail(email);
    return _users.where((u) => u.email == e).firstOrNull ??
        (throw const AuthException('No account with that email'));
  }

  Future<UserAccount> _newAccount(
    String email,
    String password,
    Role role, {
    required bool mustChangePassword,
  }) async {
    final emailError = validateEmail(email);
    if (emailError != null) throw AuthException(emailError);
    final passwordError = validatePassword(password);
    if (passwordError != null) throw AuthException(passwordError);
    final salt = PasswordHasher.newSalt();
    return UserAccount(
      email: normalizeEmail(email),
      role: role,
      salt: salt,
      passwordHash: await PasswordHasher.hash(password, salt),
      mustChangePassword: mustChangePassword,
    );
  }

  Future<UserAccount> _withPassword(
    UserAccount user,
    String password, {
    required bool mustChange,
  }) async {
    final error = validatePassword(password);
    if (error != null) throw AuthException(error);
    final salt = PasswordHasher.newSalt();
    return user.copyWith(
      salt: salt,
      passwordHash: await PasswordHasher.hash(password, salt),
      mustChangePassword: mustChange,
    );
  }

  /// Saves a changed account, keeping the session's copy in step.
  Future<void> _replace(UserAccount updated) async {
    _users = [for (final u in _users) u.email == updated.email ? updated : u];
    if (_current?.email == updated.email) _current = updated;
    await _saveUsers();
    notifyListeners();
  }

  Future<void> _setSession(UserAccount user) async {
    _current = user;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionKey, user.email);
    notifyListeners();
  }

  Future<void> _saveUsers() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _usersKey,
      jsonEncode(_users.map((u) => u.toJson()).toList()),
    );
  }
}
