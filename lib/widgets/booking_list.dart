import 'package:flutter/material.dart';

import '../models/booking_model.dart';

class BookingList extends StatelessWidget {
  const BookingList({
    super.key,
    required this.stream,
    required this.empty,
    required this.onRetry,
    this.details,
  });

  final Stream<List<Booking>> stream;
  final String empty;
  final VoidCallback onRetry;
  final Widget? Function(Booking booking)? details;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Booking>>(
    stream: stream,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load bookings.'),
              TextButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ),
        );
      }
      final bookings = snapshot.data;
      if (bookings == null) {
        return const Center(
          child: CircularProgressIndicator(semanticsLabel: 'Loading bookings'),
        );
      }
      if (bookings.isEmpty) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(empty, textAlign: TextAlign.center),
          ),
        );
      }
      return ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: bookings.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          final booking = bookings[i];
          final content = details?.call(booking);
          final styles = Theme.of(context).textTheme;
          return Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(booking.shopName, style: styles.titleMedium),
                  const SizedBox(height: 4),
                  Text(booking.statusLabel),
                  if (content != null) ...[const Divider(height: 24), content],
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
