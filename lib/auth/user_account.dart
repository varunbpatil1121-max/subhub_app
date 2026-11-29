enum Role {
  admin('Admin'),
  member('Member');

  final String label;
  const Role(this.label);
}

/// One SubHub login. Only the salted hash of the password is kept.
class UserAccount {
  final String email;
  final Role role;
  final String salt;
  final String passwordHash;

  /// Set when an admin creates the account or resets its password, so the
  /// person picks their own password on next login.
  final bool mustChangePassword;

  const UserAccount({
    required this.email,
    required this.role,
    required this.salt,
    required this.passwordHash,
    this.mustChangePassword = false,
  });

  bool get isAdmin => role == Role.admin;

  UserAccount copyWith({
    Role? role,
    String? salt,
    String? passwordHash,
    bool? mustChangePassword,
  }) => UserAccount(
    email: email,
    role: role ?? this.role,
    salt: salt ?? this.salt,
    passwordHash: passwordHash ?? this.passwordHash,
    mustChangePassword: mustChangePassword ?? this.mustChangePassword,
  );

  Map<String, dynamic> toJson() => {
    'email': email,
    'role': role.name,
    'salt': salt,
    'hash': passwordHash,
    'mustChange': mustChangePassword,
  };

  factory UserAccount.fromJson(Map<String, dynamic> j) => UserAccount(
    email: j['email'] as String,
    role: Role.values.byName(j['role'] as String),
    salt: j['salt'] as String,
    passwordHash: j['hash'] as String,
    mustChangePassword: j['mustChange'] as bool? ?? false,
  );
}
