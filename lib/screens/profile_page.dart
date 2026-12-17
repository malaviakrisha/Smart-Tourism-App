import 'dart:async';

import 'package:flutter/material.dart';

import '../services/profile_store.dart';
import 'edit_profile_page.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, this.store = const FirebaseProfileStore()});

  final ProfileStore store;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late final String? _uid;
  late final StreamSubscription<String?> _account;
  late Future<AccountProfile>? _profile;
  bool _signingOut = false;
  bool _sessionEnded = false;

  bool get _active =>
      mounted &&
      !_sessionEnded &&
      _uid != null &&
      widget.store.currentUid == _uid;

  @override
  void initState() {
    super.initState();
    _uid = widget.store.currentUid;
    _profile = _uid == null ? null : widget.store.load(_uid);
    _account = widget.store.accountChanges.listen((next) {
      if (next != _uid) _leave();
    }, onError: (_) => _leave());
  }

  @override
  void dispose() {
    _account.cancel();
    super.dispose();
  }

  void _leave() {
    if (!mounted || _sessionEnded) return;
    setState(() => _sessionEnded = true);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _edit(AccountProfile profile) async {
    if (!_active) return;
    final changed = await Navigator.of(context).push<AccountProfile>(
      MaterialPageRoute(
        builder: (_) => EditProfilePage(initial: profile, store: widget.store),
      ),
    );
    if (!mounted || !_active || changed == null || changed.uid != _uid) return;
    setState(() {
      _profile = Future.value(changed);
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Profile updated.')));
  }

  Future<void> _signOut() async {
    if (!_active || _signingOut) return;
    setState(() => _signingOut = true);
    try {
      await widget.store.signOut();
      _leave();
    } catch (_) {
      if (!mounted || !_active) return;
      setState(() => _signingOut = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not sign out. Try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('My profile', overflow: TextOverflow.ellipsis),
      ),
      body: !_active
          ? const Center(child: Text('Sign in to view your profile.'))
          : SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      FutureBuilder<AccountProfile>(
                        future: _profile,
                        builder: (context, snapshot) {
                          if (snapshot.connectionState !=
                              ConnectionState.done) {
                            return const LinearProgressIndicator(
                              semanticsLabel: 'Loading your profile',
                            );
                          }
                          final user = snapshot.data;
                          if (!_active || user == null || user.uid != _uid) {
                            return Column(
                              children: [
                                const Text('We couldn’t load your profile.'),
                                const SizedBox(height: 12),
                                OutlinedButton(
                                  onPressed: _signingOut
                                      ? null
                                      : () {
                                          if (_active) {
                                            setState(() {
                                              _profile = widget.store.load(
                                                _uid!,
                                              );
                                            });
                                          }
                                        },
                                  child: const Text('Retry'),
                                ),
                              ],
                            );
                          }
                          final role = switch (user.role) {
                            'artist' => 'Artist',
                            'tourist' => 'Traveller',
                            'admin' => 'Admin',
                            _ => 'Member',
                          };
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Align(
                                alignment: Alignment.centerLeft,
                                child: CircleAvatar(
                                  radius: 30,
                                  backgroundColor:
                                      theme.colorScheme.primaryContainer,
                                  foregroundColor:
                                      theme.colorScheme.onPrimaryContainer,
                                  child: const Icon(
                                    Icons.person_outline,
                                    size: 32,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                user.name.isEmpty ? 'Your account' : user.name,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                role,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                              const SizedBox(height: 20),
                              const Divider(),
                              for (final (label, value) in [
                                ('Email', user.email),
                                ('Phone', user.phone),
                              ]) ...[
                                const SizedBox(height: 14),
                                Text(
                                  label,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  value.isEmpty ? 'Not provided' : value,
                                  style: theme.textTheme.bodyLarge,
                                ),
                              ],
                              const SizedBox(height: 28),
                              FilledButton(
                                onPressed: _signingOut
                                    ? null
                                    : () => _edit(user),
                                child: const Text('Edit profile'),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _signingOut ? null : _signOut,
                        child: Text(_signingOut ? 'Signing out…' : 'Sign out'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
