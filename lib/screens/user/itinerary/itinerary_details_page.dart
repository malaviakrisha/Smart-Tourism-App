import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:smart_tourism/models/trip_stop.dart';
import 'package:smart_tourism/screens/maps/itinerary_map_page.dart';

class ItineraryDetailsPage extends StatelessWidget {
  const ItineraryDetailsPage({
    super.key,
    required this.itineraryId,
    required this.itineraryTitle,
  });
  final String itineraryId;
  final String itineraryTitle;

  Future<void> _remove(
    BuildContext context,
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    String name,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Remove this stop?'),
        content: Text('“$name” will be removed from this trip.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep stop'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await doc.reference.delete();
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Stop removed.')));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not remove this stop. Try again.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(itineraryTitle),
      actions: [
        IconButton(
          tooltip: 'View trip map',
          icon: const Icon(Icons.map_outlined),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ItineraryMapPage(itineraryId: itineraryId),
            ),
          ),
        ),
      ],
    ),
    body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('itinerary_items')
          .where('itineraryId', isEqualTo: itineraryId)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Could not load the saved stops.'));
        }
        final data = snapshot.data;
        if (data == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (data.docs.isEmpty) {
          return const Center(
            child: Text('There are no stops on this trip yet.'),
          );
        }
        final docs = {for (final doc in data.docs) doc.id: doc};
        final stops = TripStop.inOrder([
          for (final doc in data.docs) TripStop.saved(doc.id, doc.data()),
        ]);
        final groups = <int?, List<TripStop>>{};
        for (final stop in stops) {
          (groups[stop.day] ??= []).add(stop);
        }
        return ListView(
          padding: const EdgeInsets.all(14),
          children: [
            Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Text(
                  'Estimated stops total: ${formatTripPrice(TripStop.total(stops))}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            for (final group in groups.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
                child: Text(
                  group.key == null ? 'Day not set' : 'Day ${group.key}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              for (final stop in group.value)
                Card(
                  child: ListTile(
                    title: Text(stop.name),
                    subtitle: Text(
                      '${stop.timeLabel} · ${formatTripPrice(stop.amount)}',
                    ),
                    trailing: IconButton(
                      tooltip: 'Remove ${stop.name}',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () =>
                          _remove(context, docs[stop.id]!, stop.name),
                    ),
                  ),
                ),
            ],
          ],
        );
      },
    ),
  );
}
