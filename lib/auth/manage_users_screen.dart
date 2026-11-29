import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/service_store.dart';
import '../tasks/task_service.dart';
import '../theme.dart';
import 'auth_service.dart';
import 'user_account.dart';

/// Admin-only list of everyone who can log in on this device.
class ManageUsersScreen extends StatelessWidget {
  final AuthService auth;
  final TaskService tasks;
  const ManageUsersScreen({super.key, required this.auth, required this.tasks});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage users')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addUser(context),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Add user'),
      ),
      body: ListenableBuilder(
        listenable: auth,
        builder: (context, _) {
          final users = [...auth.users]
            ..sort((a, b) {
              // Admins first, then alphabetical.
              final byRole = a.role.index.compareTo(b.role.index);
              return byRole != 0 ? byRole : a.email.compareTo(b.email);
            });
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
            children: [
              for (final u in users)
                _UserTile(
                  user: u,
                  isMe: u.email == auth.currentUser?.email,
                  onAction: (a) => _onAction(context, u, a),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _run(
    BuildContext context,
    Future<void> Function() f, {
    String? done,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await f();
      if (done != null) {
        messenger.showSnackBar(SnackBar(content: Text(done)));
      }
    } on AuthException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _addUser(BuildContext context) async {
    final result = await showDialog<(String, Role, String)>(
      context: context,
      builder: (_) => const _AddUserDialog(),
    );
    if (result == null || !context.mounted) return;
    final (email, role, password) = result;
    await _run(context, () async {
      await auth.addUser(email, password, role);
      if (context.mounted) {
        await _showTempPassword(
          context,
          AuthService.normalizeEmail(email),
          password,
          'Account created',
        );
      }
    });
  }

  Future<void> _onAction(
    BuildContext context,
    UserAccount u,
    _UserAction a,
  ) async {
    switch (a) {
      case _UserAction.makeAdmin:
        await _run(
          context,
          () => auth.setRole(u.email, Role.admin),
          done: '${u.email} is now an admin',
        );
      case _UserAction.makeMember:
        await _run(
          context,
          () => auth.setRole(u.email, Role.member),
          done: '${u.email} is now a member',
        );
      case _UserAction.resetPassword:
        final temp = _tempPassword();
        await _run(context, () async {
          await auth.resetPassword(u.email, temp);
          if (context.mounted) {
            await _showTempPassword(context, u.email, temp, 'Password reset');
          }
        });
      case _UserAction.delete:
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text('Delete ${u.email}?'),
            content: const Text(
              'They will no longer be able to log in on this device. '
              'Their personal services and tasks are removed too.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(c).colorScheme.error,
                ),
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
        if (ok == true && context.mounted) {
          await _run(context, () async {
            await auth.deleteUser(u.email);
            await ServiceStore().deletePersonal(u.email);
            await tasks.removePerson(u.email);
          }, done: '${u.email} deleted');
        }
    }
  }

  /// Shows a new temporary password once, with a copy button.
  Future<void> _showTempPassword(
    BuildContext context,
    String email,
    String password,
    String title,
  ) {
    return showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Give $email this temporary password. '
              "They'll choose their own when they log in.",
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
              decoration: BoxDecoration(
                color: Theme.of(c).colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      password,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy',
                    icon: const Icon(Icons.copy_rounded),
                    onPressed: () =>
                        Clipboard.setData(ClipboardData(text: password)),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }
}

/// Readable temporary password: no 0/O or 1/l/I to mix up when read aloud.
String _tempPassword() {
  const chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final rnd = Random.secure();
  return List.generate(10, (_) => chars[rnd.nextInt(chars.length)]).join();
}

enum _UserAction { makeAdmin, makeMember, resetPassword, delete }

class _UserTile extends StatelessWidget {
  final UserAccount user;
  final bool isMe;
  final ValueChanged<_UserAction> onAction;

  const _UserTile({
    required this.user,
    required this.isMe,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      color: scheme.surface,
      margin: const EdgeInsets.symmetric(vertical: 5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outline),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        leading: UserAvatar(email: user.email),
        title: Text(
          user.email + (isMe ? '  (you)' : ''),
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              RoleChip(role: user.role),
              if (user.mustChangePassword)
                const _Tag('Temporary password', Icons.key_rounded),
            ],
          ),
        ),
        trailing: PopupMenuButton<_UserAction>(
          tooltip: 'Options',
          onSelected: onAction,
          itemBuilder: (_) => [
            if (user.isAdmin)
              const PopupMenuItem(
                value: _UserAction.makeMember,
                child: Text('Make member'),
              )
            else
              const PopupMenuItem(
                value: _UserAction.makeAdmin,
                child: Text('Make admin'),
              ),
            const PopupMenuItem(
              value: _UserAction.resetPassword,
              child: Text('Reset password'),
            ),
            if (!isMe)
              PopupMenuItem(
                value: _UserAction.delete,
                child: Text(
                  'Delete user',
                  style: TextStyle(color: scheme.error),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String label;
  final IconData icon;
  const _Tag(this.label, this.icon);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: scheme.onSurfaceVariant),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// Small coloured pill showing Admin or Member.
class RoleChip extends StatelessWidget {
  final Role role;
  const RoleChip({super.key, required this.role});

  @override
  Widget build(BuildContext context) {
    final admin = role == Role.admin;
    final color = admin ? AppTheme.brand : const Color(0xFF0EA5E9);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            admin ? Icons.shield_outlined : Icons.person_outline_rounded,
            size: 12,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            role.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Circle with the email's first letter, coloured per person.
class UserAvatar extends StatelessWidget {
  final String email;
  final double size;
  const UserAvatar({super.key, required this.email, this.size = 40});

  static const _colors = [
    Color(0xFF6C5CE7),
    Color(0xFFEC4899),
    Color(0xFFF97316),
    Color(0xFF22C55E),
    Color(0xFF0EA5E9),
    Color(0xFFA855F7),
  ];

  @override
  Widget build(BuildContext context) {
    final color = _colors[email.hashCode.abs() % _colors.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color, Color.lerp(color, Colors.black, 0.25)!],
        ),
      ),
      child: Text(
        email.isEmpty ? '?' : email[0].toUpperCase(),
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.42,
        ),
      ),
    );
  }
}

class _AddUserDialog extends StatefulWidget {
  const _AddUserDialog();

  @override
  State<_AddUserDialog> createState() => _AddUserDialogState();
}

class _AddUserDialogState extends State<_AddUserDialog> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  late final _password = TextEditingController(text: _tempPassword());
  Role _role = Role.member;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, (_email.text, _role, _password.text));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add a user'),
      content: SizedBox(
        width: 380,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _email,
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                validator: AuthService.validateEmail,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.alternate_email_rounded),
                ),
              ),
              const SizedBox(height: 16),
              Text('Role', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              SegmentedButton<Role>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: Role.member,
                    icon: Icon(Icons.person_outline_rounded),
                    label: Text('Member'),
                  ),
                  ButtonSegment(
                    value: Role.admin,
                    icon: Icon(Icons.shield_outlined),
                    label: Text('Admin'),
                  ),
                ],
                selected: {_role},
                onSelectionChanged: (s) => setState(() => _role = s.first),
              ),
              const SizedBox(height: 6),
              Text(
                _role == Role.admin
                    ? 'Can change the team sidebar and manage users.'
                    : 'Uses the team sidebar and can add personal services.',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _password,
                validator: AuthService.validatePassword,
                decoration: InputDecoration(
                  labelText: 'Temporary password',
                  prefixIcon: const Icon(Icons.key_rounded),
                  helperText: "They'll change it on first login",
                  suffixIcon: IconButton(
                    tooltip: 'Generate another',
                    icon: const Icon(Icons.refresh_rounded),
                    onPressed: () => _password.text = _tempPassword(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Add user')),
      ],
    );
  }
}
