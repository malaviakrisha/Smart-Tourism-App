import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../services/itinerary_cache_service.dart';
import '../../../services/trip_save_queue.dart';
import 'create_itinerary_page.dart';
import 'itinerary_details_page.dart';

class TouristItineraryPage extends StatefulWidget {
  const TouristItineraryPage({super.key});

  @override
  State<TouristItineraryPage> createState() => _TouristItineraryPageState();
}

class _TouristItineraryPageState extends State<TouristItineraryPage> {
  final _service = ItineraryCacheService.instance;
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  late final _pending = _service.pendingChanges(_uid!);
  late final _changes = FirebaseFirestore.instance
      .collection('itineraries')
      .where('touristId', isEqualTo: _uid)
      .snapshots(includeMetadataChanges: true);
  bool _syncing = false;
  int _attempt = 0;

  Future<void> _retry() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      await _service.syncPendingCreations();
    } finally {
      if (mounted) {
        setState(() {
          _syncing = false;
          _attempt++;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    if (uid == null || FirebaseAuth.instance.currentUser?.uid != uid) {
      return const Scaffold(
        body: Center(child: Text('Sign in to see your trips.')),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('My trips'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Create a trip',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CreateItineraryPage()),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: StreamBuilder<List<PendingTrip>>(
          stream: _pending,
          initialData: _service.pending(uid),
          builder: (context, draftState) => StreamBuilder(
            key: ValueKey(_attempt),
            stream: _changes,
            builder: (context, snapshot) {
              if (FirebaseAuth.instance.currentUser?.uid != uid) {
                return const SizedBox.shrink();
              }
              final drafts = draftState.data ?? const [];
              final draftIds = drafts.map((trip) => trip.id).toSet();
              final saved =
                  snapshot.data?.docs
                      .where(
                        (doc) =>
                            doc.data()['touristId'] == uid &&
                            !draftIds.contains(doc.id),
                      )
                      .toList() ??
                  [];
              final offline = snapshot.data?.metadata.isFromCache ?? false;
              return RefreshIndicator(
                onRefresh: _retry,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    if (drafts.isNotEmpty || snapshot.hasError || offline)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              snapshot.hasError
                                  ? 'Could not load saved trips. Check your connection and account.'
                                  : drafts.isNotEmpty
                                  ? 'Pending changes are saved on this device.'
                                  : 'Showing saved copies from this device.',
                            ),
                            TextButton.icon(
                              onPressed: _syncing ? null : _retry,
                              icon: const Icon(Icons.sync),
                              label: Text(_syncing ? 'Syncing…' : 'Retry sync'),
                            ),
                          ],
                        ),
                      ),
                    if (!snapshot.hasData &&
                        !snapshot.hasError &&
                        drafts.isEmpty)
                      const Center(child: CircularProgressIndicator()),
                    if (snapshot.hasData && saved.isEmpty && drafts.isEmpty)
                      Text(
                        offline
                            ? 'No saved copies here. Reconnect to see your trips.'
                            : 'No trips yet. Tap + to start one.',
                      ),
                    for (final trip in drafts)
                      ListTile(
                        leading: const Icon(Icons.cloud_upload_outlined),
                        title: Text(trip.title),
                        subtitle: const Text('Pending sync'),
                      ),
                    for (final trip in saved)
                      ListTile(
                        title: Text(
                          trip.data()['title'] is String
                              ? trip.data()['title'] as String
                              : 'Saved trip',
                        ),
                        subtitle: Text(
                          trip.metadata.hasPendingWrites
                              ? 'Pending sync'
                              : offline
                              ? 'Saved copy'
                              : 'Synced',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          if (FirebaseAuth.instance.currentUser?.uid != uid) {
                            return;
                          }
                          final title = trip.data()['title'];
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ItineraryDetailsPage(
                                itineraryId: trip.id,
                                itineraryTitle: title is String
                                    ? title
                                    : 'Saved trip',
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
