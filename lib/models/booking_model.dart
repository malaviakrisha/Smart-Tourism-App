import 'package:cloud_firestore/cloud_firestore.dart';

class Booking {
  const Booking({
    required this.id,
    required this.shopId,
    required this.shopName,
    required this.touristId,
    required this.touristName,
    required this.artistId,
    required this.status,
    this.createdAt,
    this.artistName = '',
    this.artistEmail = '',
  });

  final String id, shopId, shopName, touristId, touristName, artistId, status;
  final String artistName, artistEmail;
  final Timestamp? createdAt;

  factory Booking.fromDocument(DocumentSnapshot<Map<String, dynamic>> doc) =>
      Booking.fromMap(doc.id, doc.data() ?? const {});

  factory Booking.fromMap(String id, Map<String, dynamic> data) {
    String text(Object? value, [String fallback = '']) =>
        value is String && value.trim().isNotEmpty ? value.trim() : fallback;
    final contact = data['artistContact'];
    final created = data['createdAt'];
    final status = text(data['status'], 'unknown').toLowerCase();
    return Booking(
      id: id,
      shopId: text(data['shopId']),
      shopName: text(data['shopName'], 'Unnamed shop'),
      touristId: text(data['touristId']),
      touristName: text(data['touristName'], 'Traveller'),
      artistId: text(data['artistId']),
      status: status,
      createdAt: created is Timestamp ? created : null,
      artistName: status == 'accepted' && contact is Map
          ? text(contact['name'])
          : '',
      artistEmail: status == 'accepted' && contact is Map
          ? text(contact['email'])
          : '',
    );
  }

  String get statusLabel => switch (status) {
    'pending' => 'Pending',
    'accepted' => 'Accepted',
    'rejected' => 'Declined',
    _ => 'Status unavailable',
  };

  bool canRespond(String uid) =>
      uid.isNotEmpty && artistId == uid && status == 'pending';

  bool canShowArtistContact(String uid) =>
      uid.isNotEmpty && touristId == uid && status == 'accepted';

  static String? activeStatus(Iterable<Booking> requests) {
    String? pending;
    for (final booking in requests) {
      if (booking.status == 'accepted') return 'accepted';
      if (booking.status == 'pending') pending = 'pending';
    }
    return pending;
  }

  // A stable ID per attempt. Existing historical or declined requests remain.
  static String requestId(String touristId, String shopId, int priorCount) =>
      'request_${touristId}_${shopId}_$priorCount';
}
