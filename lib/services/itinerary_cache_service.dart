import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;

import 'backend_auth_service.dart';
import 'trip_query.dart';
import 'trip_save_queue.dart';

class ItineraryCacheService {
  static final instance = ItineraryCacheService._();
  ItineraryCacheService._();

  final Box _cacheBox = Hive.box('itineraries_cache');
  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  late final _queue = TripSaveQueue(
    currentUid: () => _uid,
    keys: () => _cacheBox.keys.whereType<String>(),
    read: (key) => _cacheBox.get(key),
    write: (key, value) => _cacheBox.put(key, value),
    remove: (key) => _cacheBox.delete(key),
    save: _persist,
  );

  Future<TripResult> getItinerary(
    TripQuery query,
    bool Function() active,
  ) async {
    final uid = _uid;
    if (uid == null) throw const TripFailure('Sign in to plan your trip.');
    bool current() => active() && _uid == uid;
    final result = await query.load(
      uid: uid,
      isCurrent: current,
      read: (key) => _cacheBox.get(key),
      write: (key, value) => _cacheBox.put(key, value),
      remove: (key) => _cacheBox.delete(key),
      send: () async {
        try {
          return await BackendAuthService.instance.postTrip(
            uid,
            query.toJson(),
            current,
          );
        } on FirebaseAuthException catch (error) {
          if (error.code == 'network-request-failed') {
            throw http.ClientException('Offline');
          }
          throw const TripFailure('Please sign in again to plan your trip.');
        }
      },
    );
    if (!current()) throw StateError('Search or account changed.');
    if (!result.fromCache && result.trip.isValid) {
      try {
        await _queue.enqueue(
          PendingTrip.create(
            uid,
            'Trip to ${result.trip.destination}',
            plan: result.trip,
          ),
        );
        unawaited(syncPendingCreations());
      } catch (_) {
        if (current()) {
          throw const TripFailure(
            'The trip could not be saved on this device. Please retry.',
          );
        }
      }
    }
    if (!current()) throw StateError('Search or account changed.');
    return result;
  }

  Future<void> queueOfflineItineraryCreation(
    String title, {
    String? region,
  }) async {
    final uid = _uid;
    if (uid == null) throw StateError('Sign in to save a trip.');
    final trip = PendingTrip.create(uid, title, region: region);
    await _queue.enqueue(trip);
    unawaited(syncPendingCreations());
  }

  List<PendingTrip> pending(String uid) => _queue.pending(uid);

  Stream<List<PendingTrip>> pendingChanges(String uid) async* {
    yield pending(uid);
    await for (final _ in _cacheBox.watch()) {
      if (_uid != uid) return;
      yield pending(uid);
    }
  }

  Future<void> syncPendingCreations() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      await _queue.sync(uid);
    } catch (_) {
      debugPrint('Trip sync paused; the saved copy will be retried.');
    }
  }

  Future<void> _persist(PendingTrip item) async {
    void checkOwner() {
      if (_uid != item.uid) throw StateError('Account changed');
    }

    checkOwner();
    final db = FirebaseFirestore.instance;
    final parent = db.collection('itineraries').doc(item.id);
    final stops = db.collection('itinerary_items');
    final plan = item.plan;

    // Firestore transactions do not report success from the offline cache.
    // The parent read serializes concurrent retries; the write is all-or-none.
    await db.runTransaction<void>(
      (tx) async {
        checkOwner();
        final snapshot = await tx.get(parent);
        checkOwner();
        final previous = snapshot.data();
        if (previous != null && previous['touristId'] != item.uid) {
          throw StateError('Saved trip belongs to a different account');
        }
        if (previous?['saveRevision'] == item.revision) return;
        if (previous != null && plan == null) return;

        final count = previous?['generatedCount'];
        final oldCount = count is int && count >= 0 && count <= 48 ? count : 0;
        final freshCount = plan?.checkpoints.length ?? 0;
        // Verify ownership of any surplus slot before removing it. Never clean
        // up pre-versioned, unlabelled items or manual stops on regeneration.
        final obsolete = <DocumentReference<Map<String, dynamic>>>[];
        for (var i = freshCount; i < oldCount; i++) {
          final ref = stops.doc(item.stopId(i));
          final old = (await tx.get(ref)).data();
          if (old?['source'] == 'planner' &&
              old?['itineraryId'] == item.id &&
              old?['touristId'] == item.uid) {
            obsolete.add(ref);
          }
        }
        checkOwner();
        tx.set(parent, {
          'touristId': item.uid,
          'saveRevision': item.revision,
          if (previous?['title'] == null) 'title': item.title,
          if (previous?['createdAt'] == null)
            'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          if (item.region != null) 'region': item.region,
          if (plan != null) ...{
            'source': 'planner',
            'budgetTier': plan.budgetTier,
            'durationDays': plan.durationDays,
            'totalCost': plan.totalCost,
            'generatedCount': freshCount,
          },
        }, SetOptions(merge: true));
        for (final ref in obsolete) {
          tx.delete(ref);
        }
        for (var i = 0; i < freshCount; i++) {
          tx.set(stops.doc(item.stopId(i)), item.generatedStop(i));
        }
      },
      timeout: const Duration(seconds: 12),
      maxAttempts: 2,
    );
  }
}
