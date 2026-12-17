import 'dart:async';
import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../models/itinerary_item.dart';

/// One durable record per owner and trip. A retry always addresses the same
/// document; an interrupted acknowledgement never creates a second trip.
class PendingTrip {
  final String uid;
  final String id;
  final String title;
  final String revision;
  final String? region;
  final Itinerary? plan;

  PendingTrip({
    required this.uid,
    required this.id,
    required this.title,
    required this.revision,
    this.region,
    this.plan,
  });

  factory PendingTrip.create(
    String uid,
    String title, {
    Itinerary? plan,
    String? region,
  }) {
    final text = title.trim();
    if (uid.isEmpty || text.isEmpty || text.length > 120) {
      throw const FormatException('Enter a trip name (up to 120 characters).');
    }
    if (plan != null &&
        (!plan.isValid ||
            plan.checkpoints.isEmpty ||
            plan.checkpoints.length > 48)) {
      throw const FormatException('Only complete plans can be saved.');
    }
    return PendingTrip(
      uid: uid,
      title: text,
      plan: plan,
      id: plan?.id ?? 'custom_${const Uuid().v4()}',
      revision: const Uuid().v4(),
      region: plan?.region ?? region,
    );
  }

  static String prefix(String uid) =>
      'pending_${const Uuid().v5(Uuid.NAMESPACE_URL, uid)}_';
  String get key => '${prefix(uid)}$id';

  String encode() => jsonEncode({
    'uid': uid,
    'id': id,
    'revision': revision,
    'title': title,
    if (region != null) 'region': region,
    if (plan != null) 'plan': plan!.toMap(),
  });

  static PendingTrip? decode(String owner, String key, Object? value) {
    if (value is! String) return null;
    try {
      final map = jsonDecode(value) as Map<String, dynamic>;
      final id = map['id'] as String;
      if (map['uid'] != owner ||
          !RegExp(r'^(trip|custom)_[a-f0-9-]{36}$').hasMatch(id) ||
          key != '${prefix(owner)}$id') {
        return null;
      }
      final plan = map['plan'] == null
          ? null
          : Itinerary.fromMap(id, map['plan'] as Map<String, dynamic>);
      if ((plan != null) != id.startsWith('trip_')) return null;
      if (plan != null &&
          (!plan.isValid ||
              plan.checkpoints.isEmpty ||
              plan.checkpoints.length > 48)) {
        return null;
      }
      return PendingTrip(
        uid: owner,
        id: id,
        title: map['title'] as String,
        revision: map['revision'] as String,
        region: (map['region'] as String?) ?? plan?.region,
        plan: plan,
      );
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  /// Generated IDs are disjoint from manually added shops. Only previously
  /// generated indices beyond the new end can be retired, never all stops.
  String stopId(int index) => 'planner_${id}_$index';

  Map<String, dynamic> generatedStop(int index) {
    final trip = plan!;
    final cp = trip.checkpoints[index];
    final perDay = (trip.checkpoints.length / trip.durationDays).ceil();
    return {
      'itineraryId': id,
      'touristId': uid,
      'source': 'planner',
      'shopName': cp.name,
      'category': 'attraction',
      'price': cp.cost,
      if (cp.latitude.isFinite && cp.longitude.isFinite) ...{
        'latitude': cp.latitude,
        'longitude': cp.longitude,
      },
      'day': cp.dayNumber ?? (index ~/ perDay + 1),
      'timeSlot': cp.timeSlot ?? cp.recommendedHour,
      'recommendedHour': cp.recommendedHour,
      'sequence': index,
    };
  }
}

class TripSaveQueue {
  TripSaveQueue({
    required this.currentUid,
    required this.keys,
    required this.read,
    required this.write,
    required this.remove,
    required this.save,
  });

  final String? Function() currentUid;
  final Iterable<String> Function() keys;
  final Object? Function(String) read;
  final Future<void> Function(String, String) write;
  final Future<void> Function(String) remove;
  final Future<void> Function(PendingTrip) save;
  final _running = <String, Future<void>>{};
  final _added = <String>{};

  List<PendingTrip> pending(String uid) {
    if (currentUid() != uid) return const [];
    final prefix = PendingTrip.prefix(uid);
    return [
      for (final key in keys().where((k) => k.startsWith(prefix)))
        if (PendingTrip.decode(uid, key, read(key)) case final PendingTrip item)
          item,
    ];
  }

  Future<void> enqueue(PendingTrip trip) async {
    if (currentUid() != trip.uid) throw StateError('Account changed');
    await write(trip.key, trip.encode());
    if (_running.containsKey(trip.uid)) _added.add(trip.uid);
  }

  Future<void> sync(String uid) {
    if (currentUid() != uid) return Future.value();
    return _running.putIfAbsent(
      uid,
      () => _drain(uid).whenComplete(() {
        _running.remove(uid);
        if (_added.remove(uid)) unawaited(sync(uid));
      }),
    );
  }

  Future<void> _drain(String uid) async {
    for (final item in pending(uid)) {
      if (currentUid() != uid) return;
      try {
        await save(item);
        if (currentUid() != uid) return;
        final latest = PendingTrip.decode(uid, item.key, read(item.key));
        // A newer regeneration may have arrived while this save was in flight.
        if (latest?.revision == item.revision) await remove(item.key);
      } catch (_) {
        // Keep the exact operation durable until a later, authenticated retry.
      }
    }
  }
}
