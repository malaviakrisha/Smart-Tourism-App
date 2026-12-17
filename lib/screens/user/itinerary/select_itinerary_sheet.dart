import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

class SelectItinerarySheet extends StatefulWidget {
  const SelectItinerarySheet({
    super.key,
    required this.shopId,
    required this.shopData,
  });
  final String shopId;
  final Map<String, dynamic> shopData;

  @override
  State<SelectItinerarySheet> createState() => _SelectItinerarySheetState();
}

class _SelectItinerarySheetState extends State<SelectItinerarySheet> {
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

  Future<void> _save(
    String uid,
    DocumentReference<Map<String, dynamic>> trip,
  ) async {
    if (_saving) return;
    final data = widget.shopData;
    final amount = data['price'];
    if (amount is! num || !amount.isFinite || amount < 0) {
      setState(
        () => _error = 'This listing does not have a valid estimated price.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final firestore = FirebaseFirestore.instance;
      final items = firestore.collection('itinerary_items');
      final id = const Uuid().v5(
        Uuid.NAMESPACE_URL,
        '${trip.id}/${widget.shopId}',
      );
      final ref = items.doc('manual_$id');
      final legacy = await items.where('itineraryId', isEqualTo: trip.id).get();
      if (legacy.docs.any((doc) => doc.data()['shopId'] == widget.shopId)) {
        throw const _SheetFailure('This shop is already on the trip.');
      }
      await firestore.runTransaction((transaction) async {
        final parent = await transaction.get(trip);
        final existing = await transaction.get(ref);
        if (parent.data()?['touristId'] != uid ||
            FirebaseAuth.instance.currentUser?.uid != uid) {
          throw const _SheetFailure(
            'This trip is no longer available to your account.',
          );
        }
        if (existing.exists) {
          throw const _SheetFailure('This shop is already on the trip.');
        }
        final allowedDays = _days(parent.data()?['durationDays']);
        if (_day < 1 || _day > allowedDays) {
          throw const _SheetFailure('Choose a day within the trip duration.');
        }
        transaction.set(ref, {
          'itineraryId': trip.id,
          'touristId': uid,
          'shopId': widget.shopId,
          'shopName': data['name'] is String ? data['name'] : 'Shop',
          'category': data['category'] is String ? data['category'] : '',
          'price': amount.toDouble(),
          if (data['location'] is String) 'location': data['location'],
          if (data['latitude'] is num) 'latitude': data['latitude'],
          if (data['longitude'] is num) 'longitude': data['longitude'],
          'day': _day,
          'timeSlot': _slot,
          'recommendedHour': _slot,
          'source': 'manual',
        });
      });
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

  int _days(Object? value) =>
      value is int && value > 0 ? value.clamp(1, 14) : 14;

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      return const SafeArea(
        child: Padding(
          padding: EdgeInsets.all(22),
          child: Text('Sign in to add a stop.'),
        ),
      );
    }
    return SafeArea(
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('itineraries')
            .where('touristId', isEqualTo: uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Padding(
              padding: EdgeInsets.all(22),
              child: Text('Could not load your trips.'),
            );
          }
          final data = snapshot.data;
          if (data == null) {
            return const Padding(
              padding: EdgeInsets.all(22),
              child: Center(
                heightFactor: 1,
                child: CircularProgressIndicator(),
              ),
            );
          }
          if (data.docs.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(22),
              child: Text('Create a trip first, then add this shop.'),
            );
          }
          final byId = {for (final doc in data.docs) doc.id: doc};
          final trip = byId[_trip] ?? data.docs.first;
          final allowed = _days(trip.data()['durationDays']);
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
                Text(
                  'Add a stop',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey(trip.id),
                  initialValue: trip.id,
                  decoration: const InputDecoration(labelText: 'Trip'),
                  isExpanded: true,
                  items: [
                    for (final item in data.docs)
                      DropdownMenuItem(
                        value: item.id,
                        child: Text(
                          item.data()['title'] as String? ?? 'Untitled trip',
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
                      DropdownMenuItem(
                        value: slot.key,
                        child: Text(slot.value),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (slot) => setState(() => _slot = slot ?? 'morning'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: _saving || _day > allowed
                      ? null
                      : () => _save(uid, trip.reference),
                  child: Text(_saving ? 'Adding…' : 'Add shop'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SheetFailure implements Exception {
  const _SheetFailure(this.message);
  final String message;
}
