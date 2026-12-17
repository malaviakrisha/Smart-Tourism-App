import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../utils/plan_utils.dart';

class ArtistPaymentPage extends StatefulWidget {
  const ArtistPaymentPage({
    super.key,
    this.artistId,
    this.access,
    this.onActivated,
  });

  final String? artistId;
  final ArtistDemoAccess? access;
  final VoidCallback? onActivated;

  @override
  State<ArtistPaymentPage> createState() => _ArtistPaymentPageState();
}

class _ArtistPaymentPageState extends State<ArtistPaymentPage> {
  bool _busy = false;
  String? _message;

  String? get _uid => widget.artistId ?? FirebaseAuth.instance.currentUser?.uid;
  ArtistDemoAccess get _access => widget.access ?? ArtistDemoAccess.instance();

  Future<void> _demonstrate(String uid) async {
    if (_busy || _uid != uid) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _access.activate(uid);
      if (!mounted || _uid != uid) return;
      setState(() => _message = 'Demo access is active. Nothing was charged.');
      widget.onActivated?.call();
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Could not unlock demo access. Try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    if (uid == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Demo access')),
        body: const Center(child: Text('Sign in to use the artist demo.')),
      );
    }
    final active = _access.isActive(uid);
    final styles = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Demo access')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Icon(Icons.storefront_outlined, size: 44),
          const SizedBox(height: 16),
          Text('Artist tools demo', style: styles.headlineSmall),
          const SizedBox(height: 8),
          const Text(
            'Try the payment button to unlock new listings and booking decisions on this device.',
          ),
          const SizedBox(height: 8),
          const Text(
            'Demo only. No payment provider, payment details, or charge.',
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: active || _busy ? null : () => _demonstrate(uid),
            icon: Icon(
              active ? Icons.check_circle_outline : Icons.lock_open_outlined,
            ),
            label: Text(
              active
                  ? 'Demo access active'
                  : _busy
                  ? 'Unlocking…'
                  : 'Simulate payment',
            ),
          ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Semantics(liveRegion: true, child: Text(_message!)),
            ),
        ],
      ),
    );
  }
}
