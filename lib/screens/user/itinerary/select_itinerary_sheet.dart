import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../services/india_regions.dart';

typedef TripChoice = ({String id, Map<String, dynamic> data});
typedef FixtureStopWriter =
    Future<void> Function(String tripId, int day, String slot);

class SelectItinerarySheet extends StatefulWidget {
  const SelectItinerarySheet({
    super.key,
    required this.shopId,
    required this.shopData,
    this.trips,
    this.writer,
    this.regions,
  });

  final String shopId;
  final Map<String, dynamic> shopData;
  final Stream<List<TripChoice>>? trips;
  final FixtureStopWriter? writer;
  final Future<IndiaRegionIndex> Function()? regions;

  @override
  State<SelectItinerarySheet> createState() => _SelectItinerarySheetState();
}

class _SelectItinerarySheetState extends State<SelectItinerarySheet> {
  late final _uid = widget.trips == null
      ? FirebaseAuth.instance.currentUser?.uid
      : null;
  late final _regions = (widget.regions ?? IndiaRegionIndex.load)();
  late final _trips =
      widget.trips ??
      FirebaseFirestore.instance
          .collection('itineraries')
          .where('touristId', isEqualTo: _uid)
          .snapshots()
          .map(
            (snapshot) => [
              for (final doc in snapshot.docs) (id: doc.id, data: doc.data()),
            ],
          );

  String? _trip;
  String _slot = 'morning';
  int _day = 1;
  bool _saving = false;
  String? _error;

  static const _slots = {
    'morning': 'Morning',
    'afternoon': 'Afternoon',
    'evening': 'Evening',
  };

  Future<void> _save(IndiaRegionIndex index, TripChoice trip) async {
    if (_saving) return;
    if (!index.permitsStop(trip.data, widget.shopData)) {
      setState(
        () => _error = 'Choose a trip in the same state as this listing.',
      );
      return;
    }
    final day = _day, slot = _slot;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (widget.writer case final writer?) {
        await writer(trip.id, day, slot);
      } else {
        await _writeStop(index, trip.id, day, slot);
      }
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Added to trip.')));
        Navigator.of(context).pop();
      }
    } on _SheetFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not add the stop. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _writeStop(
    IndiaRegionIndex index,
    String tripId,
    int day,
    String slot,
  ) async {
    final firestore = FirebaseFirestore.instance;
    final trip = firestore.collection('itineraries').doc(tripId);
    final listing = firestore.collection('marketplace').doc(widget.shopId);
    final items = firestore.collection('itinerary_items');
    final id = const Uuid().v5(Uuid.NAMESPACE_URL, '$tripId/${widget.shopId}');
    final ref = items.doc('manual_$id');
    final legacy = await items
        .where('itineraryId', isEqualTo: tripId)
        .get(const GetOptions(source: Source.server));
    if (legacy.docs.any((doc) => doc.data()['shopId'] == widget.shopId)) {
      throw const _SheetFailure('This shop is already on the trip.');
    }
    await firestore.runTransaction((transaction) async {
      final tripNow = (await transaction.get(trip)).data();
      final listingNow = (await transaction.get(listing)).data();
      final stopNow = await transaction.get(ref);
      final uid = _uid;
      if (uid == null ||
          tripNow == null ||
          tripNow['touristId'] != uid ||
          FirebaseAuth.instance.currentUser?.uid != uid) {
        throw const _SheetFailure(
          'This trip is no longer available to your account.',
        );
      }
      if (listingNow == null) {
        throw const _SheetFailure('This listing is no longer available.');
      }
      // Fresh reads inside the transaction: no stale card address/price or
      // stale itinerary region can bypass the same-state check at save time.
      if (!index.permitsStop(tripNow, listingNow)) {
        throw const _SheetFailure(
          'The listing no longer matches this trip’s state.',
        );
      }
      if (stopNow.exists) {
        throw const _SheetFailure('This shop is already on the trip.');
      }
      if (day < 1 || day > _days(tripNow['durationDays'])) {
        throw const _SheetFailure('Choose a day within the trip duration.');
      }
      final price = listingNow['price'];
      if (price is! num || !price.isFinite || price < 0 || price > 10000000) {
        throw const _SheetFailure(
          'This listing does not have a valid estimated price.',
        );
      }
      transaction.set(ref, {
        'itineraryId': tripId,
        'touristId': uid,
        'shopId': widget.shopId,
        'shopName': listingNow['name'] is String ? listingNow['name'] : 'Shop',
        'category': listingNow['category'] is String
            ? listingNow['category']
            : '',
        'price': price.toDouble(),
        if (listingNow['location'] is String)
          'location': listingNow['location'],
        'latitude': listingNow['latitude'],
        'longitude': listingNow['longitude'],
        'day': day,
        'timeSlot': slot,
        'recommendedHour': slot,
        'source': 'manual',
      });
    });
  }

  int _days(Object? value) =>
      value is int && value > 0 ? value.clamp(1, 14) : 14;

  Widget _notice(String message, {bool credit = true}) => Padding(
    padding: const EdgeInsets.all(20),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message),
        if (credit) ...[
          const SizedBox(height: 8),
          Text(regionAttribution, style: Theme.of(context).textTheme.bodySmall),
        ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (widget.trips == null &&
        (_uid == null || FirebaseAuth.instance.currentUser?.uid != _uid)) {
      return SafeArea(child: _notice('Sign in to add a stop.', credit: false));
    }
    return SafeArea(
      child: FutureBuilder<IndiaRegionIndex>(
        future: _regions,
        builder: (context, geography) {
          if (geography.hasError) {
            return _notice('Trip states could not be checked. Try again.');
          }
          final index = geography.data;
          if (index == null) {
            return const Padding(
              padding: EdgeInsets.all(20),
              child: LinearProgressIndicator(),
            );
          }
          final state = index.atPin(
            widget.shopData['latitude'],
            widget.shopData['longitude'],
          );
          if (state == null) {
            return _notice(
              'The listing’s state could not be verified from its map pin. It can’t be added to a trip yet.',
            );
          }
          return StreamBuilder<List<TripChoice>>(
            stream: _trips,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _notice('Could not load your trips.');
              }
              final all = snapshot.data;
              if (all == null) {
                return const Padding(
                  padding: EdgeInsets.all(20),
                  child: LinearProgressIndicator(),
                );
              }
              final eligible = [
                for (final choice in all)
                  if (index.tripRegion(choice.data) == state) choice,
              ];
              final missingRegion = all.any(
                (choice) => index.tripRegion(choice.data) == null,
              );
              if (eligible.isEmpty) {
                return _notice(
                  missingRegion
                      ? 'No confirmed trips match $state. Older trips without a verifiable state are unchanged. Create a new trip for $state to add this listing.'
                      : 'This listing is in $state. Create a trip for $state before adding it.',
                );
              }
              return _form(index, state, eligible, missingRegion);
            },
          );
        },
      ),
    );
  }

  Widget _form(
    IndiaRegionIndex index,
    String state,
    List<TripChoice> trips,
    bool missingRegion,
  ) {
    final byId = {for (final item in trips) item.id: item};
    final trip = byId[_trip] ?? trips.first;
    final allowed = _days(trip.data['durationDays']);

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Add a stop', style: Theme.of(context).textTheme.headlineSmall),
          Text('Showing trips in $state only.'),
          if (missingRegion)
            Text(
              'Older trips without a verifiable state aren’t offered.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: ValueKey(trip.id),
            initialValue: trip.id,
            decoration: const InputDecoration(labelText: 'Trip'),
            isExpanded: true,
            items: [
              for (final item in trips)
                DropdownMenuItem(
                  value: item.id,
                  child: Text(
                    item.data['title'] is String
                        ? item.data['title'] as String
                        : 'Untitled trip',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: _saving
                ? null
                : (id) => setState(() {
                    _trip = id;
                    _day = 1;
                  }),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<int>(
            key: ValueKey((trip.id, allowed)),
            initialValue: _day.clamp(1, allowed),
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Day'),
            items: [
              for (var day = 1; day <= allowed; day++)
                DropdownMenuItem(value: day, child: Text('Day $day')),
            ],
            onChanged: _saving
                ? null
                : (day) => setState(() => _day = day ?? 1),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _slot,
            decoration: const InputDecoration(labelText: 'Time'),
            items: [
              for (final slot in _slots.entries)
                DropdownMenuItem(value: slot.key, child: Text(slot.value)),
            ],
            onChanged: _saving
                ? null
                : (slot) => setState(() => _slot = slot ?? 'morning'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _saving || _day > allowed
                ? null
                : () => _save(index, trip),
            child: Text(_saving ? 'Adding…' : 'Add shop'),
          ),
          Text(regionAttribution, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _SheetFailure implements Exception {
  const _SheetFailure(this.message);
  final String message;
}
