import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'auth.dart';
import 'screens/admin/admin_home_page.dart';
import 'screens/artist/artist_home_page.dart';
import 'screens/login_register_page.dart';
import 'screens/user/user_home_page.dart';
import 'services/backend_auth_service.dart';
import 'services/itinerary_cache_service.dart';

// A pushed detail route must not remain above a login/recovery screen.
void _returnToRoot(BuildContext context) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (context.mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  });
}

class WidgetTree extends StatefulWidget {
  const WidgetTree({super.key});

  @override
  State<WidgetTree> createState() => _WidgetTreeState();
}

class _WidgetTreeState extends State<WidgetTree> {
  String? _previousUid;
  late final _account = AuthService().authStateChanges.map((user) {
    if (mounted && _previousUid != null && _previousUid != user?.uid) {
      _returnToRoot(context);
    }
    _previousUid = user?.uid;
    BackendAuthService.instance.bind(user?.uid);
    return user;
  });

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: _account,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final user = snapshot.data;
      if (user == null) return const LoginRegisterPage();
      return ProfileGate(key: ValueKey(user.uid), uid: user.uid);
    },
  );
}

typedef ProfileStatus = ({bool exists, bool cached, String? role});

/// A live profile subscription closes the Firebase signup/profile creation race.
/// Unknown roles have no implicit permissions; admins need a server snapshot.
class ProfileGate extends StatefulWidget {
  const ProfileGate({
    super.key,
    required this.uid,
    this.watch,
    this.home,
    this.service,
  });

  final String uid;
  final Stream<ProfileStatus> Function(String)? watch;
  final Widget Function(String)? home;
  final AuthService? service;

  @override
  State<ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<ProfileGate> {
  late Stream<ProfileStatus> _profile = _listen();
  String? _previousRole;

  Stream<ProfileStatus> _listen() {
    if (widget.watch != null) return widget.watch!(widget.uid);
    return FirebaseFirestore.instance
        .collection('users')
        .doc(widget.uid)
        .snapshots(includeMetadataChanges: true)
        .map((doc) {
          final role = doc.data()?['role'];
          return (
            exists: doc.exists,
            cached: doc.metadata.isFromCache || doc.metadata.hasPendingWrites,
            role: role is String ? role : null,
          );
        });
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<ProfileStatus>(
    stream: _profile,
    builder: (context, state) {
      if (state.connectionState == ConnectionState.waiting) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final data = state.data;
      final nextRole =
          data != null &&
              data.exists &&
              !state.hasError &&
              !(data.role == 'admin' && data.cached)
          ? data.role
          : null;
      if (_previousRole != null && _previousRole != nextRole) {
        _returnToRoot(context);
      }
      _previousRole = nextRole;
      if (!state.hasError && data != null) {
        final role = data.role;
        if (data.exists &&
            role != null &&
            (registrationRoles.containsKey(role) ||
                role == 'admin' && !data.cached)) {
          if (widget.home != null) return widget.home!(role);
          return switch (role) {
            'admin' => const AdminHomePage(),
            'artist' => const ArtistHomePage(),
            _ => const _TripSync(child: UserHomePage()),
          };
        }
        if (!data.exists && !data.cached) {
          return ValueListenableBuilder<bool>(
            valueListenable: AuthService.provisioning,
            builder: (_, creating, _) => creating
                ? const Scaffold(
                    body: Center(child: CircularProgressIndicator()),
                  )
                : LoginRegisterPage(
                    missingProfileUid: widget.uid,
                    service: widget.service,
                  ),
          );
        }
      }
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Could not confirm your profile. Check your connection and retry.',
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => setState(() => _profile = _listen()),
                    child: const Text('Retry'),
                  ),
                  TextButton(
                    onPressed: (widget.service ?? AuthService()).signOut,
                    child: const Text('Sign out'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _TripSync extends StatefulWidget {
  const _TripSync({required this.child});
  final Widget child;

  @override
  State<_TripSync> createState() => _TripSyncState();
}

class _TripSyncState extends State<_TripSync> {
  Timer? _retry;
  late final AppLifecycleListener _lifecycle;

  void _resume() {
    _retry?.cancel();
    // Reads only the owner's local queue; no connectivity probe or Firestore
    // request is made when the queue is empty.
    final service = ItineraryCacheService.instance;
    unawaited(service.syncPendingCreations());
    _retry = Timer.periodic(const Duration(seconds: 45), (_) {
      unawaited(service.syncPendingCreations());
    });
  }

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: _resume,
      onPause: () => _retry?.cancel(),
    );
    _resume();
  }

  @override
  void dispose() {
    _retry?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
