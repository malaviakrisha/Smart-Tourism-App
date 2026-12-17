import 'package:hive_flutter/hive_flutter.dart';

/// A locally simulated unlock. This is not a payment or an authorization
/// boundary. Firestore rules still govern who may write an owned record.
abstract interface class ArtistDemoAccess {
  factory ArtistDemoAccess(Box<dynamic> box) = _HiveArtistDemoAccess;

  factory ArtistDemoAccess.instance() =>
      ArtistDemoAccess(Hive.box('itineraries_cache'));

  static String keyFor(String uid) {
    if (uid.isEmpty) throw ArgumentError.value(uid, 'uid');
    return 'artist_demo_access_v1_$uid';
  }

  bool isActive(String uid);
  Future<void> activate(String uid);
  Stream<bool> watch(String uid);
}

class _HiveArtistDemoAccess implements ArtistDemoAccess {
  _HiveArtistDemoAccess(this._box);

  final Box<dynamic> _box;

  @override
  bool isActive(String uid) => _box.get(ArtistDemoAccess.keyFor(uid)) == true;

  @override
  Future<void> activate(String uid) =>
      _box.put(ArtistDemoAccess.keyFor(uid), true);

  @override
  Stream<bool> watch(String uid) => _box
      .watch(key: ArtistDemoAccess.keyFor(uid))
      .map((event) => event.value == true);
}
