class Checkpoint {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final double cost;
  final String recommendedHour;
  final int? dayNumber;
  final String? timeSlot;

  const Checkpoint({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.cost,
    required this.recommendedHour,
    this.dayNumber,
    this.timeSlot,
  });

  factory Checkpoint.fromMap(Map<String, dynamic> map) => Checkpoint(
    id: map['id'] as String? ?? '',
    name: map['name'] as String? ?? '',
    latitude: (map['latitude'] as num?)?.toDouble() ?? double.nan,
    longitude: (map['longitude'] as num?)?.toDouble() ?? double.nan,
    cost: (map['cost'] as num?)?.toDouble() ?? 0,
    recommendedHour:
        (map['recommended_hour'] ?? map['recommendedHour']) as String? ?? '',
    dayNumber: (map['day_number'] ?? map['dayNumber']) as int?,
    timeSlot: (map['time_slot'] ?? map['timeSlot']) as String?,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'latitude': latitude.isFinite ? latitude : null,
    'longitude': longitude.isFinite ? longitude : null,
    'cost': cost,
    'recommended_hour': recommendedHour,
    if (dayNumber != null) 'day_number': dayNumber,
    if (timeSlot != null) 'time_slot': timeSlot,
  };
}

class Itinerary {
  final String id;
  final String destination;
  final String? region;
  final int durationDays;
  final String budgetTier;
  final double totalCost;
  final List<Checkpoint> checkpoints;
  final bool isValid;
  final List<String> validationErrors;
  final bool availabilityVerified;
  final String? availabilityNote;

  const Itinerary({
    required this.id,
    required this.destination,
    this.region,
    required this.durationDays,
    required this.budgetTier,
    required this.totalCost,
    required this.checkpoints,
    required this.isValid,
    required this.validationErrors,
    this.availabilityVerified = false,
    this.availabilityNote,
  });

  factory Itinerary.fromMap(String id, Map<String, dynamic> map) {
    final checkpointsRaw = map['checkpoints'] as List? ?? const [];
    return Itinerary(
      id: id,
      destination: map['destination'] as String? ?? '',
      region: map['region'] as String?,
      durationDays: (map['duration_days'] ?? map['durationDays']) as int? ?? 1,
      budgetTier:
          (map['budget_tier'] ?? map['budgetTier']) as String? ?? 'budget',
      totalCost:
          ((map['total_cost'] ?? map['totalCost']) as num?)?.toDouble() ?? 0,
      checkpoints: [
        for (final item in checkpointsRaw)
          Checkpoint.fromMap(Map<String, dynamic>.from(item as Map)),
      ],
      isValid: (map['is_valid'] ?? map['isValid']) as bool? ?? true,
      validationErrors: List<String>.from(
        map['validation_errors'] ?? map['validationErrors'] ?? const [],
      ),
      availabilityVerified: map['availability_verified'] == true,
      availabilityNote: map['availability_note'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
    'destination': destination,
    if (region != null) 'region': region,
    'duration_days': durationDays,
    'budget_tier': budgetTier,
    'total_cost': totalCost,
    'checkpoints': checkpoints.map((checkpoint) => checkpoint.toMap()).toList(),
    'is_valid': isValid,
    'validation_errors': validationErrors,
    'availability_verified': availabilityVerified,
    if (availabilityNote != null) 'availability_note': availabilityNote,
  };
}
