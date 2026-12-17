import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../models/itinerary_item.dart';

typedef TripResult = ({Itinerary trip, bool fromCache});
typedef TripLookup = Future<TripResult> Function(TripQuery, bool Function());

/// Use the same normalized request for the network call, cache identity and
/// response check. The previous unscoped cache can contain Uttarakhand samples
/// labelled as Kerala and must never be used, not even for an offline request.
class TripQuery {
  static const version = 'fixed-48-v1';
  static const maxAge = Duration(hours: 24);
  final String destination;
  final String budgetTier;
  final int durationDays;
  final List<String> interests;

  TripQuery({
    required String destination,
    required this.budgetTier,
    required this.durationDays,
    List<String> interests = const [],
  }) : destination = destination.trim().replaceAll(RegExp(r'\s+'), ' '),
       interests = List.unmodifiable(
         (interests
             .map((item) => item.trim().toLowerCase())
             .where((item) => item.isNotEmpty)
             .toSet()
             .toList()
           ..sort()),
       ) {
    if (this.destination.isEmpty || this.destination.length > 100) {
      throw const FormatException('Enter a destination up to 100 characters.');
    }
  }

  Map<String, dynamic> toJson() => {
    'destination': destination,
    'budget_tier': budgetTier,
    'duration_days': durationDays,
    'interests': interests,
  };

  String keyFor(String uid) {
    // Hive limits string keys to 255 bytes. The UUID is a compact deterministic
    // identifier, not an access control mechanism.
    final identity = jsonEncode([
      version,
      uid,
      destination.toLowerCase(),
      budgetTier,
      durationDays,
      interests,
    ]);
    return 'trip_${const Uuid().v5(Uuid.NAMESPACE_URL, identity)}';
  }

  Itinerary _parse(String key, Map<String, dynamic> data) {
    if (data['catalogue_version'] != version ||
        data['destination'] is! String ||
        (data['destination'] as String).toLowerCase() !=
            destination.toLowerCase() ||
        data['duration_days'] != durationDays ||
        data['budget_tier'] != budgetTier ||
        data['is_valid'] is! bool ||
        data['checkpoints'] is! List) {
      throw const FormatException('The plan does not match this search.');
    }
    final trip = Itinerary.fromMap(key, data);
    if (trip.isValid &&
        (trip.checkpoints.isEmpty || trip.validationErrors.isNotEmpty)) {
      throw const FormatException('Incomplete itinerary.');
    }
    return trip;
  }

  Future<TripResult> load({
    required String uid,
    required bool Function() isCurrent,
    required Future<http.Response> Function() send,
    required Object? Function(String) read,
    required Future<void> Function(String, String) write,
    required Future<void> Function(String) remove,
    DateTime Function() now = DateTime.now,
  }) async {
    final key = keyFor(uid);
    void checkCurrent() {
      if (!isCurrent()) throw StateError('Search or account changed.');
    }

    TripResult offline() {
      checkCurrent();
      try {
        final encoded = read(key);
        if (encoded is String) {
          final entry = jsonDecode(encoded) as Map<String, dynamic>;
          final age = now().millisecondsSinceEpoch - (entry['savedAt'] as int);
          if (entry['key'] == key && age >= 0 && age < maxAge.inMilliseconds) {
            final trip = _parse(key, entry['response'] as Map<String, dynamic>);
            if (trip.isValid) return (trip: trip, fromCache: true);
          }
        }
      } on FormatException {
        // Corrupt entries are a cache miss, not an app crash.
      } on TypeError {
        // Never deserialize a previous schema as the current plan.
      }
      throw const TripFailure(
        'No connection and no recent saved plan for this search. Reconnect and try again.',
      );
    }

    checkCurrent();
    final http.Response response;
    try {
      response = await send().timeout(const Duration(seconds: 20));
    } on TimeoutException {
      return offline();
    } on SocketException {
      return offline();
    } on http.ClientException {
      return offline();
    }
    checkCurrent();
    // An HTTP rejection (including authorization failure) is not offline.
    if (response.statusCode != 200) {
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const TripFailure('Please sign in again to plan your trip.');
      }
      throw const TripFailure(
        'The planner could not complete this search. Please try again.',
      );
    }

    final Map<String, dynamic> data;
    final Itinerary trip;
    try {
      data =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      trip = _parse(key, data);
    } on FormatException {
      await remove(key);
      throw const TripFailure(
        'The planner returned an outdated or mismatched trip. Please retry.',
      );
    } on TypeError {
      await remove(key);
      throw const TripFailure(
        'The planner returned an incomplete trip. Please retry.',
      );
    }

    if (trip.isValid) {
      await write(
        key,
        jsonEncode({
          'key': key,
          'savedAt': now().millisecondsSinceEpoch,
          'response': data,
        }),
      );
    } else {
      // A new no-match or partial response supersedes any previous valid result.
      await remove(key);
    }
    checkCurrent();
    return (trip: trip, fromCache: false);
  }
}

class TripFailure implements Exception {
  final String message;
  const TripFailure(this.message);
}
