import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:hive_flutter/hive_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:smart_tourism/services/backend_auth_service.dart';
import 'package:smart_tourism/models/itinerary_item.dart';
import 'package:flutter/foundation.dart';

class ItineraryCacheService {
  final Box _cacheBox = Hive.box('itineraries_cache');
  final String _backendUrl = "http://127.0.0.1:7860"; // Update with actual server host url
  
  // Singleton instance
  static final ItineraryCacheService instance = ItineraryCacheService._internal();
  ItineraryCacheService._internal();

  /// 🔹 FETCH ITINERARY
  /// Tries to query remote FastAPI server. If offline or error, loads from Hive cache.
  Future<Itinerary> getItinerary({
    required String destination,
    required String budgetTier,
    required int durationDays,
    List<String>? interests,
  }) async {
    final String cacheKey = "${destination.toLowerCase()}_${budgetTier}_$durationDays";
    
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("User is not authenticated via Firebase.");
      
      // Retrieve authenticated headers (automatically injects the backend JWT)
      final headers = await BackendAuthService.instance.getAuthHeaders();
      
      // Make HTTP request to FastAPI backend
      final response = await http.post(
        Uri.parse("$_backendUrl/api/v1/itinerary/query"),
        headers: headers,
        body: jsonEncode({
          'destination': destination,
          'budget_tier': budgetTier,
          'duration_days': durationDays,
          'interests': interests ?? [],
        }),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(response.body);
        
        // Cache the raw JSON string in Hive
        await _cacheBox.put(cacheKey, response.body);
        
        final itinerary = Itinerary.fromMap(cacheKey, data);
        
        // Save to Firestore in background for centralized cloud backup
        _backupToFirestore(itinerary);
        
        return itinerary;
      } else {
        throw HttpException("Server returned status: ${response.statusCode}");
      }
    } catch (e) {
      // Offline or network error -> Attempt Hive Cache Read
      final cachedJson = _cacheBox.get(cacheKey);
      if (cachedJson != null) {
        final Map<String, dynamic> data = jsonDecode(cachedJson);
        return Itinerary.fromMap(cacheKey, data);
      }
      
      // No cache exists -> generate local fallback itinerary to prevent crashing
      return Itinerary(
        id: cacheKey,
        destination: destination,
        durationDays: durationDays,
        budgetTier: budgetTier,
        totalCost: 0.0,
        checkpoints: [],
        isValid: false,
        validationErrors: ["Unable to contact server. No offline cached itinerary found for this destination."],
      );
    }
  }

  /// 🔹 OFFLINE UPDATE QUEUE & SYNCHRONIZER
  /// Saves offline creations to local cache and queues them to sync back to Firestore when online.
  Future<void> queueOfflineItineraryCreation(String title) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final String localId = "offline_${DateTime.now().millisecondsSinceEpoch}";
    final Map<String, dynamic> pendingData = {
      'id': localId,
      'touristId': uid,
      'title': title,
      'createdAt': DateTime.now().toIso8601String(),
    };

    // Save locally in offline list
    final List<dynamic> currentOffline = _cacheBox.get('pending_sync_queue', defaultValue: []);
    currentOffline.add(pendingData);
    await _cacheBox.put('pending_sync_queue', currentOffline);

    // Try to trigger synchronization immediately in background (if connection has recovered)
    syncPendingCreations();
  }

  /// Synchronize pending offline queues with Firestore
  Future<void> syncPendingCreations() async {
    final List<dynamic> queue = _cacheBox.get('pending_sync_queue', defaultValue: []);
    if (queue.isEmpty) return;

    final List<dynamic> remaining = [];
    
    for (var item in queue) {
      try {
        final Map<String, dynamic> data = Map<String, dynamic>.from(item);
        
        // Check internet connection
        final lookup = await InternetAddress.lookup('google.com').timeout(const Duration(seconds: 4));
        if (lookup.isNotEmpty && lookup[0].rawAddress.isNotEmpty) {
          // Connected! Sync to Firestore
          await FirebaseFirestore.instance.collection('itineraries').add({
            'touristId': data['touristId'],
            'title': data['title'],
            'createdAt': FieldValue.serverTimestamp(),
          });
          
          // Successfully synced! Do not add to remaining list
        } else {
          remaining.add(item);
        }
      } catch (_) {
        // Verification failed (offline) -> Keep in queue
        remaining.add(item);
      }
    }

    await _cacheBox.put('pending_sync_queue', remaining);
  }

  /// Centralized Backup of Itineraries and associated checkpoints to Cloud Firestore
  Future<void> _backupToFirestore(Itinerary itinerary) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    try {
      final docRef = FirebaseFirestore.instance.collection('itineraries').doc(itinerary.id);
      
      // Save metadata
      await docRef.set({
        'touristId': uid,
        'title': "Trip to ${itinerary.destination}",
        'budgetTier': itinerary.budgetTier,
        'durationDays': itinerary.durationDays,
        'totalCost': itinerary.totalCost,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // Clear old checkpoints & write fresh ones
      final itemColl = FirebaseFirestore.instance.collection('itinerary_items');
      final query = await itemColl.where('itineraryId', isEqualTo: itinerary.id).get();
      
      // Batch deletion
      final batch = FirebaseFirestore.instance.batch();
      for (var doc in query.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();

      // Batch write new checkpoints
      final writeBatch = FirebaseFirestore.instance.batch();
      final int totalStops = itinerary.checkpoints.length;
      final int stopsPerDay = (totalStops / itinerary.durationDays).ceil().clamp(1, 99);
      for (int i = 0; i < itinerary.checkpoints.length; i++) {
        final cp = itinerary.checkpoints[i];
        final int dayNumber = (i ~/ stopsPerDay) + 1;
        final doc = itemColl.doc();
        writeBatch.set(doc, {
          'itineraryId': itinerary.id,
          'shopName': cp.name,
          'latitude': cp.latitude,
          'longitude': cp.longitude,
          'price': cp.cost.toInt(),
          'timeSlot': cp.recommendedHour,
          'category': 'attraction',
          'day': dayNumber,
        });
      }
      await writeBatch.commit();
      
    } catch (e) {
      // Fail silently, cache handles local availability
      debugPrint("Firestore background backup failed: $e");
    }
  }
}
