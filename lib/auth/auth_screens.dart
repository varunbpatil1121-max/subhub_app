import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/settings_sheet.dart';
import 'auth_service.dart';

/// Shared frame for the sign-in screens: soft brand glow behind a card.
class _AuthShell extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;

  const _AuthShell({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(-0.6, -1.0),
            radius: 1.4,
            colors: [
              AppTheme.brand.withValues(alpha: 0.22),
              scheme.surfaceContainerLowest,
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  children: [
                    const BrandMark(size: 64),
                    const SizedBox(height: 16),
                    Text(
                      'SubHub',
                      style: text.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: scheme.outline),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.brand.withValues(alpha: 0.10),
                            blurRadius: 30,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            title,
                            style: text.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            subtitle,
                            style: text.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 22),
                          child,
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Password field with a show/hide eye.
class PasswordField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String? Function(String?)? validator;
  final TextInputAction action;
  final VoidCallback? onSubmitted;

  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.validator,
    this.action = TextInputAction.next,
    this.onSubmitted,
  });

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    obscureText: _hidden,
    autocorrect: false,
    enableSuggestions: false,
    textInputAction: widget.action,
    validator: widget.validator,
    onFieldSubmitted: (_) => widget.onSubmitted?.call(),
    decoration: InputDecoration(
      labelText: widget.label,
      prefixIcon: const Icon(Icons.lock_outline_rounded),
      // ExcludeFocus: "Next" on the keyboard should go to the next field,
      // not stop on this eye button.
      suffixIcon: ExcludeFocus(
        child: IconButton(
          tooltip: _hidden ? 'Show password' : 'Hide password',
          icon: Icon(
            _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          ),
          onPressed: () => setState(() => _hidden = !_hidden),
        ),
      ),
    ),
  );
}

/// Red box under a form for errors like "Wrong email or password".
class _ErrorBanner extends StatelessWidget {
  final String? message;
  const _ErrorBanner(this.message);

  @override
  Widget build(BuildContext context) {
    if (message == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 18, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message!,
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}

/// Filled button that shows a spinner while [busy].
class _SubmitButton extends StatelessWidget {
  final String label;
  final bool busy;
  final VoidCallback onPressed;

  const _SubmitButton({
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: busy ? null : onPressed,
    child: busy
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: Colors.white,
            ),
          )
        : Text(label),
  );
}

/// Runs [action], showing a spinner and turning [AuthException]s into an
/// error message. Shared by every form below.
mixin _Submitting<T extends StatefulWidget> on State<T> {
  final formKey = GlobalKey<FormState>();
  bool busy = false;
  String? error;

  Future<void> submit(Future<void> Function() action) async {
    if (!formKey.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } on AuthException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

// ---- First run ---------------------------------------------------------------

class SetupScreen extends StatefulWidget {
  final AuthService auth;
  const SetupScreen({super.key, required this.auth});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen>
    with _Submitting<SetupScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _go() =>
      submit(() => widget.auth.createFirstAdmin(_email.text, _password.text));

  @override
  Widget build(BuildContext context) => _AuthShell(
    title: 'Create the admin account',
    subtitle:
        'This is the first account on this device. The admin sets '
        "up the team's services and adds everyone else.",
    child: Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ErrorBanner(error),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textInputAction: TextInputAction.next,
            validator: AuthService.validateEmail,
            decoration: const InputDecoration(
              labelText: 'Work email',
              prefixIcon: Icon(Icons.alternate_email_rounded),
            ),
          ),
          const SizedBox(height: 14),
          PasswordField(
            controller: _password,
            label: 'Password',
            validator: AuthService.validatePassword,
          ),
          const SizedBox(height: 14),
          PasswordField(
            controller: _confirm,
            label: 'Confirm password',
            action: TextInputAction.done,
            onSubmitted: _go,
            validator: (v) =>
                v != _password.text ? "Passwords don't match" : null,
          ),
          const SizedBox(height: 20),
          _SubmitButton(
            label: 'Create admin account',
            busy: busy,
            onPressed: _go,
          ),
        ],
      ),
    ),
  );
}

// ---- Login -------------------------------------------------------------------

class LoginScreen extends StatefulWidget {
  final AuthService auth;
  const LoginScreen({super.key, required this.auth});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with _Submitting<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _go() => submit(() => widget.auth.login(_email.text, _password.text));

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _AuthShell(
      title: 'Welcome back',
      subtitle: 'Log in to open your team workspace.',
      child: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ErrorBanner(error),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              validator: AuthService.validateEmail,
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.alternate_email_rounded),
              ),
            ),
            const SizedBox(height: 14),
            PasswordField(
              controller: _password,
              label: 'Password',
              action: TextInputAction.done,
              onSubmitted: _go,
              validator: (v) =>
                  (v ?? '').isEmpty ? 'Enter your password' : null,
            ),
            const SizedBox(height: 20),
            _SubmitButton(label: 'Log in', busy: busy, onPressed: _go),
            const SizedBox(height: 14),
            Text(
              'No account? Ask your SubHub admin to add you.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

// ---- Change password ---------------------------------------------------------

/// Shown full-screen after logging in with a temporary password, or pushed
/// from settings when someone wants to change theirs.
class ChangePasswordScreen extends StatefulWidget {
  final AuthService auth;

  /// True right after an admin created or reset the account.
  final bool forced;

  const ChangePasswordScreen({
    super.key,
    required this.auth,
    this.forced = false,
  });

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen>
    with _Submitting<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _go() => submit(() async {
    await widget.auth.changePassword(_current.text, _new.text);
    if (!mounted) return;
    if (!widget.forced) {
      Navigator.pop(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Password changed')));
    }
  });

  @override
  Widget build(BuildContext context) {
    final email = widget.auth.currentUser?.email ?? '';
    final form = Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ErrorBanner(error),
          PasswordField(
            controller: _current,
            label: widget.forced ? 'Temporary password' : 'Current password',
            validator: (v) => (v ?? '').isEmpty ? 'Enter it here' : null,
          ),
          const SizedBox(height: 14),
          PasswordField(
            controller: _new,
            label: 'New password',
            validator: AuthService.validatePassword,
          ),
          const SizedBox(height: 14),
          PasswordField(
            controller: _confirm,
            label: 'Confirm new password',
            action: TextInputAction.done,
            onSubmitted: _go,
            validator: (v) => v != _new.text ? "Passwords don't match" : null,
          ),
          const SizedBox(height: 20),
          _SubmitButton(label: 'Save password', busy: busy, onPressed: _go),
          if (widget.forced) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: busy ? null : widget.auth.logout,
              child: const Text('Log out'),
            ),
          ],
        ],
      ),
    );

    if (widget.forced) {
      return _AuthShell(
        title: 'Choose your password',
        subtitle:
            '$email was set up with a temporary password. '
            'Pick your own to continue.',
        child: form,
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Change password')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: form,
            ),
          ),
        ),
      ),
    );
  }
}
