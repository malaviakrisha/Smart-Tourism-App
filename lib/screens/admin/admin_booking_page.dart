import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../models/booking_model.dart';
import '../../services/booking_service.dart';
import '../../widgets/booking_list.dart';

class AdminBookingsPage extends StatefulWidget {
  const AdminBookingsPage({super.key});

  @override
  State<AdminBookingsPage> createState() => _AdminBookingsPageState();
}

class _AdminBookingsPageState extends State<AdminBookingsPage> {
  Stream<List<Booking>>? _stream;

  @override
  void initState() {
    super.initState();
    if (FirebaseAuth.instance.currentUser != null) {
      _stream = BookingService().watchAdmin();
    }
  }

  @override
  Widget build(BuildContext context) {
    final stream = _stream;
    return Scaffold(
      appBar: AppBar(title: const Text('All bookings')),
      body: stream == null
          ? const Center(child: Text('Sign in to see bookings.'))
          : BookingList(
              stream: stream,
              empty: 'No bookings yet.',
              onRetry: () =>
                  setState(() => _stream = BookingService().watchAdmin()),
              details: (booking) => Text('Traveller: ${booking.touristName}'),
            ),
    );
  }
}
