import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/booking_model.dart';
import '../models/shop_model.dart';
import 'db_service.dart';

class BookingService {
  BookingService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;
  CollectionReference<Map<String, dynamic>> get _bookings =>
      _db.collection('booking_requests');

  Query<Map<String, dynamic>> _travellerShop(String uid, String shopId) =>
      _bookings
          .where('touristId', isEqualTo: uid)
          .where('shopId', isEqualTo: shopId);

  List<Booking> _rows(QuerySnapshot<Map<String, dynamic>> snap) =>
      snap.docs.map(Booking.fromDocument).toList()..sort(
        (a, b) => (b.createdAt?.millisecondsSinceEpoch ?? 0).compareTo(
          a.createdAt?.millisecondsSinceEpoch ?? 0,
        ),
      );

  Stream<List<Booking>> watchForShop(String uid, String shopId) =>
      _travellerShop(uid, shopId).snapshots().map(_rows);

  Stream<List<Booking>> watchTraveller(String uid) =>
      _bookings.where('touristId', isEqualTo: uid).snapshots().map(_rows);

  Stream<List<Booking>> watchArtist(String uid) =>
      _bookings.where('artistId', isEqualTo: uid).snapshots().map(_rows);

  Stream<List<Booking>> watchAdmin() => _bookings.snapshots().map(_rows);

  /// Returns false if a current request already exists or another client wins.
  /// The initial server query covers historical, randomly named requests.
  Future<bool> request({
    required String travellerId,
    required String shopId,
    required BookingVisit visit,
    required bool Function() isCurrent,
  }) async {
    if (visit.isBefore(DateTime.now())) {
      throw const BookingFailure('Choose today or a future visit date.');
    }
    final history = await _travellerShop(
      travellerId,
      shopId,
    ).get(const GetOptions(source: Source.server));
    if (Booking.activeStatus(_rows(history)) != null) return false;
    final newRef = _bookings.doc(
      Booking.requestId(travellerId, shopId, history.size),
    );
    return _db.runTransaction((tx) async {
      final guard = await tx.get(newRef);
      if (guard.exists) return false;
      final listing = await tx.get(
        _db.collection(DBService.marketplace).doc(shopId),
      );
      final profile = await tx.get(_db.collection('users').doc(travellerId));
      final data = listing.data();
      final traveller = profile.data();
      if (!isCurrent() || traveller?['role'] != 'tourist') {
        throw const BookingFailure(
          'Sign in as a traveller to request a booking.',
        );
      }
      final seller = shopText(data?['ownerId']);
      if (data == null || seller.isEmpty || seller == travellerId) {
        throw const BookingFailure(
          'This shop is no longer accepting booking requests.',
        );
      }
      if (visit.isBefore(DateTime.now())) {
        throw const BookingFailure('Choose today or a future visit date.');
      }
      tx.set(newRef, {
        'shopId': shopId,
        'shopName': shopText(data['name'], 'Unnamed shop'),
        'touristId': travellerId,
        'touristName': shopText(traveller?['name'], 'Traveller'),
        'artistId': seller,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
        ...visit.toMap(),
      });
      return true;
    });
  }

  Future<bool> decide({
    required String bookingId,
    required String artistId,
    required bool accept,
    required bool Function() isCurrent,
  }) async {
    final ref = _bookings.doc(bookingId);
    return _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final booking = Booking.fromDocument(snap);
      if (!snap.exists || !booking.canRespond(artistId) || !isCurrent()) {
        return false;
      }
      final profile = await tx.get(_db.collection('users').doc(artistId));
      if (profile.data()?['role'] != 'artist' || !isCurrent()) return false;
      final data = profile.data();
      final name = shopText(data?['name']);
      final email = shopText(data?['email']);
      tx.update(ref, {
        'status': accept ? 'accepted' : 'rejected',
        'decidedAt': FieldValue.serverTimestamp(),
        if (accept && name.isNotEmpty && email.isNotEmpty)
          'artistContact': {'name': name, 'email': email},
      });
      return true;
    });
  }
}

class BookingFailure implements Exception {
  const BookingFailure(this.message);
  final String message;
}
