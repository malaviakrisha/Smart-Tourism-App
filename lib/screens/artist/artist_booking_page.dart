import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../models/booking_model.dart';
import '../../services/booking_service.dart';
import '../../utils/plan_utils.dart';
import '../../widgets/booking_list.dart';
import 'artist_payment_page.dart';

class ArtistBookingsPage extends StatefulWidget {
  const ArtistBookingsPage({
    super.key,
    this.artistId,
    this.watchRequests,
    this.demoAccess,
  });

  final String? artistId;
  final Stream<List<Booking>> Function(String artistId)? watchRequests;
  final ArtistDemoAccess? demoAccess;

  @override
  State<ArtistBookingsPage> createState() => _ArtistBookingsPageState();
}

class _ArtistBookingsPageState extends State<ArtistBookingsPage> {
  final Set<String> _acting = {};
  String? _uid;
  Stream<List<Booking>>? _stream;
  ArtistDemoAccess? _access;

  @override
  void initState() {
    super.initState();
    _uid = widget.artistId ?? FirebaseAuth.instance.currentUser?.uid;
    if (_uid case final uid?) {
      _stream = _watch(uid);
      _access = widget.demoAccess ?? ArtistDemoAccess.instance();
    }
  }

  Stream<List<Booking>> _watch(String uid) =>
      widget.watchRequests?.call(uid) ?? BookingService().watchArtist(uid);

  bool _current(String uid) =>
      mounted &&
      FirebaseAuth.instance.currentUser?.uid == uid &&
      (_access?.isActive(uid) ?? false);

  Future<void> _decide(Booking booking, String uid, bool accept) async {
    if (!_current(uid) || !_acting.add(booking.id)) return;
    setState(() {});
    try {
      if (accept) {
        final agreed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Accept booking?'),
            content: const Text(
              'The traveller will be able to see the name and email from your artist profile.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Accept'),
              ),
            ],
          ),
        );
        if (agreed != true || !_current(uid)) return;
      }
      final changed = await BookingService().decide(
        bookingId: booking.id,
        artistId: uid,
        accept: accept,
        isCurrent: () => _current(uid),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              changed
                  ? (accept ? 'Booking accepted.' : 'Booking declined.')
                  : 'That request is no longer pending.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update this booking. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _acting.remove(booking.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    final stream = _stream;
    final access = _access;
    return Scaffold(
      appBar: AppBar(title: const Text('Booking requests')),
      body: uid == null || stream == null || access == null
          ? const Center(child: Text('Sign in to see your booking requests.'))
          : StreamBuilder<bool>(
              stream: access.watch(uid),
              builder: (context, snapshot) {
                final active = access.isActive(uid);
                return Column(
                  children: [
                    if (!active)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  'Simulate payment to unlock booking decisions. No charge.',
                                ),
                                TextButton(
                                  onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => const ArtistPaymentPage(),
                                    ),
                                  ),
                                  child: const Text('Open demo access'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    Expanded(
                      child: BookingList(
                        stream: stream,
                        empty: 'No booking requests yet.',
                        onRetry: () => setState(() => _stream = _watch(uid)),
                        details: (booking) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Traveller: ${booking.touristName}'),
                            if (active && booking.canRespond(uid))
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  FilledButton(
                                    onPressed: _acting.contains(booking.id)
                                        ? null
                                        : () => _decide(booking, uid, true),
                                    child: const Text('Accept'),
                                  ),
                                  OutlinedButton(
                                    onPressed: _acting.contains(booking.id)
                                        ? null
                                        : () => _decide(booking, uid, false),
                                    child: const Text('Decline'),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}
