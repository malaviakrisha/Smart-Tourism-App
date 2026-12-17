import 'itinerary_item.dart';

String formatTripPrice(num amount) {
  final paise = (amount * 100).round();
  final digits = (paise.abs() ~/ 100).toString();
  final groups = <String>[];
  var remaining = digits;
  var size = 3;
  while (remaining.length > size) {
    groups.insert(0, remaining.substring(remaining.length - size));
    remaining = remaining.substring(0, remaining.length - size);
    size = 2;
  }
  groups.insert(0, remaining);
  final fractional = paise.abs() % 100;
  return '${paise < 0 ? '-' : ''}₹${groups.join(',')}'
      '${fractional == 0 ? '' : '.${fractional.toString().padLeft(2, '0')}'}';
}

class TripStop {
  final String id;
  final String name;
  final String category;
  final int? day;
  final String timeSlot;
  final String daypart;
  final double amount;
  final double? latitude;
  final double? longitude;

  const TripStop({
    required this.id,
    required this.name,
    this.category = '',
    this.day,
    this.timeSlot = '',
    this.daypart = '',
    this.amount = 0,
    this.latitude,
    this.longitude,
  });

  factory TripStop.checkpoint(Checkpoint value) => TripStop(
    id: value.id,
    name: value.name,
    day: value.dayNumber,
    timeSlot: value.timeSlot ?? '',
    daypart: value.recommendedHour,
    amount: value.cost,
    latitude: value.latitude,
    longitude: value.longitude,
    category: 'Attraction',
  );

  factory TripStop.saved(String id, Map<String, dynamic> data) => TripStop(
    id: id,
    name: data['shopName'] is String
        ? data['shopName'] as String
        : 'Unnamed stop',
    category: data['category'] is String ? data['category'] as String : '',
    day: data['day'] is int && (data['day'] as int) > 0
        ? data['day'] as int
        : null,
    daypart: data['recommendedHour'] is String
        ? data['recommendedHour'] as String
        : '',
    timeSlot: data['timeSlot'] is String ? data['timeSlot'] as String : '',
    amount: data['price'] is num && (data['price'] as num).isFinite
        ? (data['price'] as num).toDouble()
        : 0,
    latitude: data['latitude'] is num
        ? (data['latitude'] as num).toDouble()
        : null,
    longitude: data['longitude'] is num
        ? (data['longitude'] as num).toDouble()
        : null,
  );

  String get timeLabel {
    final value = timeSlot.isNotEmpty ? timeSlot : daypart;
    return switch (value.toLowerCase()) {
      'morning' => 'Morning',
      'afternoon' => 'Afternoon',
      'evening' => 'Evening',
      '' => 'Time not set',
      _ => value,
    };
  }

  bool get hasCoordinates {
    final lat = latitude, lon = longitude;
    return lat != null &&
        lon != null &&
        lat.isFinite &&
        lon.isFinite &&
        lat.abs() <= 90 &&
        lon.abs() <= 180 &&
        (lat != 0 || lon != 0);
  }

  int get minuteOfDay {
    final start = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(timeSlot);
    if (start != null) {
      final hour = int.parse(start[1]!);
      final minute = int.parse(start[2]!);
      if (hour < 24 && minute < 60) return hour * 60 + minute;
    }
    final period = daypart.isNotEmpty ? daypart : timeSlot;
    return switch (period.toLowerCase()) {
      'morning' => 9 * 60,
      'afternoon' => 14 * 60,
      'evening' => 18 * 60,
      _ => 24 * 60,
    };
  }

  static List<TripStop> inOrder(Iterable<TripStop> stops) =>
      [...stops]..sort((a, b) {
        final dayOrder = (a.day ?? 999).compareTo(b.day ?? 999);
        if (dayOrder != 0) return dayOrder;
        final timeOrder = a.minuteOfDay.compareTo(b.minuteOfDay);
        return timeOrder == 0 ? a.name.compareTo(b.name) : timeOrder;
      });

  static double total(Iterable<TripStop> stops) =>
      stops.fold<int>(0, (paise, stop) => paise + (stop.amount * 100).round()) /
      100;
}
