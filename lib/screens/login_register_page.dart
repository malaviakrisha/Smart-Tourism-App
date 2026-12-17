import 'package:flutter/material.dart';

import '../auth.dart';

/// Also used to resume a signup if the app closed before its profile saved.
class LoginRegisterPage extends StatefulWidget {
  const LoginRegisterPage({super.key, this.missingProfileUid, this.service});

  final String? missingProfileUid;
  final AuthService? service;

  @override
  State<LoginRegisterPage> createState() => _LoginRegisterPageState();
}

class _LoginRegisterPageState extends State<LoginRegisterPage> {
  late final _auth = widget.service ?? AuthService();
  late bool _login = widget.missingProfileUid == null;
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  String _role = 'tourist';
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    for (final controller in [_email, _password, _name, _phone]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final uid = widget.missingProfileUid;
    String? error;
    if (uid == null &&
        (!_email.text.trim().contains('@') || _password.text.isEmpty)) {
      error = 'Enter your email and password.';
    } else if (!_login) {
      error = profileError(role: _role, name: _name.text, phone: _phone.text);
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (uid != null) {
        error = await _auth.finishProfile(
          uid,
          role: _role,
          name: _name.text,
          phone: _phone.text,
        );
      } else if (_login) {
        error = await _auth.signIn(
          email: _email.text,
          password: _password.text,
        );
      } else {
        error = await _auth.signUp(
          email: _email.text,
          password: _password.text,
          role: _role,
          name: _name.text,
          phone: _phone.text,
        );
      }
    } catch (_) {
      error = 'Something went wrong. Please retry.';
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final recovery = widget.missingProfileUid != null;
    final theme = Theme.of(context);
    final action = recovery
        ? 'Finish profile'
        : _login
        ? 'Sign in'
        : 'Create account';
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Icon(
                        Icons.explore_outlined,
                        size: 42,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      recovery
                          ? 'Finish your profile'
                          : _login
                          ? 'Welcome back'
                          : 'Plan your next trip',
                      style: theme.textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      recovery
                          ? 'Your account is ready. Save your profile to continue.'
                          : _login
                          ? 'Sign in to open your saved trips.'
                          : 'Choose how you’ll use the app.',
                    ),
                    const SizedBox(height: 24),
                    if (!recovery) ...[
                      TextField(
                        controller: _email,
                        enabled: !_busy,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        decoration: const InputDecoration(labelText: 'Email'),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _password,
                        enabled: !_busy,
                        obscureText: _obscure,
                        autocorrect: false,
                        enableSuggestions: false,
                        autofillHints: [
                          _login
                              ? AutofillHints.password
                              : AutofillHints.newPassword,
                        ],
                        decoration: InputDecoration(
                          labelText: 'Password',
                          suffixIcon: IconButton(
                            tooltip: _obscure
                                ? 'Show password'
                                : 'Hide password',
                            onPressed: () =>
                                setState(() => _obscure = !_obscure),
                            icon: Icon(
                              _obscure
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (!_login) ...[
                      const SizedBox(height: 16),
                      TextField(
                        controller: _name,
                        enabled: !_busy,
                        textCapitalization: TextCapitalization.words,
                        autofillHints: const [AutofillHints.name],
                        decoration: const InputDecoration(
                          labelText: 'Full name',
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _phone,
                        enabled: !_busy,
                        keyboardType: TextInputType.phone,
                        autofillHints: const [AutofillHints.telephoneNumber],
                        decoration: const InputDecoration(
                          labelText: 'Phone (optional)',
                        ),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        initialValue: _role,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Account type',
                        ),
                        items: [
                          for (final option in registrationRoles.entries)
                            DropdownMenuItem(
                              value: option.key,
                              child: Text(option.value),
                            ),
                        ],
                        onChanged: _busy
                            ? null
                            : (value) {
                                if (value != null) {
                                  setState(() => _role = value);
                                }
                              },
                      ),
                    ],
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            _error!,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ),
                      ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: Text(_busy ? 'Please wait…' : action),
                    ),
                    if (recovery)
                      TextButton(
                        onPressed: _busy ? null : _auth.signOut,
                        child: const Text('Sign out'),
                      )
                    else
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                _login = !_login;
                                _error = null;
                                _obscure = true;
                              }),
                        child: Text(
                          _login
                              ? 'Create an account'
                              : 'Already registered? Sign in',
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
