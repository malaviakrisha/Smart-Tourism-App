import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../models/booking_model.dart';
import '../../services/booking_service.dart';
import '../../widgets/booking_list.dart';

class TouristBookingsPage extends StatefulWidget {
  const TouristBookingsPage({super.key});

  @override
  State<TouristBookingsPage> createState() => _TouristBookingsPageState();
}

class _TouristBookingsPageState extends State<TouristBookingsPage> {
  String? _uid;
  Stream<List<Booking>>? _stream;

  @override
  void initState() {
    super.initState();
    _uid = FirebaseAuth.instance.currentUser?.uid;
    if (_uid case final uid?) _stream = BookingService().watchTraveller(uid);
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    final stream = _stream;
    return Scaffold(
      appBar: AppBar(title: const Text('My bookings')),
      body: uid == null || stream == null
          ? const Center(child: Text('Sign in to see your bookings.'))
          : BookingList(
              stream: stream,
              empty:
                  'No bookings yet. You can request one from a shop in the marketplace.',
              onRetry: () => setState(
                () => _stream = BookingService().watchTraveller(uid),
              ),
              details: (booking) {
                if (!booking.canShowArtistContact(uid)) return null;
                if (booking.artistName.isEmpty && booking.artistEmail.isEmpty) {
                  return const Text(
                    'The artist’s contact details are not available for this booking.',
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Artist contact'),
                    if (booking.artistName.isNotEmpty) Text(booking.artistName),
                    if (booking.artistEmail.isNotEmpty)
                      SelectableText(booking.artistEmail),
                  ],
                );
              },
            ),
    );
  }
}
