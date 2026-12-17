import 'package:cloud_firestore/cloud_firestore.dart';

enum BookingSlot {
  morning('Morning'),
  afternoon('Afternoon'),
  evening('Evening');

  const BookingSlot(this.label);
  final String label;
}

class BookingVisit {
  BookingVisit({required DateTime date, required this.slot})
    : date = _civilDate(date);

  /// A calendar day represented without a clock time or any UTC conversion.
  final DateTime date;
  final BookingSlot slot;

  static DateTime _civilDate(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day);

  static final _datePattern = RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$');

  String get dateKey =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  bool isBefore(DateTime day) => date.isBefore(_civilDate(day));

  Map<String, String> toMap() => {'visitDate': dateKey, 'visitSlot': slot.name};

  /// Old, incomplete, or malformed records do not imply an appointment.
  static BookingVisit? fromMap(Map<String, dynamic> data) {
    final day = data['visitDate'];
    if (day is! String || !_datePattern.hasMatch(day)) return null;
    final date = DateTime.tryParse('${day}T00:00:00Z');
    if (date == null || date.year < 1) return null;
    for (final slot in BookingSlot.values) {
      if (slot.name != data['visitSlot']) continue;
      final visit = BookingVisit(date: date, slot: slot);
      return visit.dateKey == day ? visit : null;
    }
    return null;
  }
}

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
    this.visit,
    this.artistName = '',
    this.artistEmail = '',
  });

  final String id, shopId, shopName, touristId, touristName, artistId, status;
  final String artistName, artistEmail;
  final Timestamp? createdAt;
  final BookingVisit? visit;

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
      visit: BookingVisit.fromMap(data),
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
