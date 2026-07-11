class Checkpoint {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final double cost;
  final String recommendedHour;

  Checkpoint({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.cost,
    required this.recommendedHour,
  });

  factory Checkpoint.fromMap(Map<String, dynamic> map) {
    return Checkpoint(
      id: map['id'] ?? '',
      name: map['name'] ?? '',
      latitude: (map['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 0.0,
      cost: (map['cost'] as num?)?.toDouble() ?? 0.0,
      recommendedHour: map['recommended_hour'] ?? map['recommendedHour'] ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'latitude': latitude,
      'longitude': longitude,
      'cost': cost,
      'recommended_hour': recommendedHour,
    };
  }
}

class Itinerary {
  final String id;
  final String destination;
  final int durationDays;
  final String budgetTier;
  final double totalCost;
  final List<Checkpoint> checkpoints;
  final bool isValid;
  final List<String> validationErrors;

  Itinerary({
    required this.id,
    required this.destination,
    required this.durationDays,
    required this.budgetTier,
    required this.totalCost,
    required this.checkpoints,
    required this.isValid,
    required this.validationErrors,
  });

  factory Itinerary.fromMap(String id, Map<String, dynamic> map) {
    final List<dynamic> checkpointsRaw = map['checkpoints'] ?? [];
    return Itinerary(
      id: id,
      destination: map['destination'] ?? '',
      durationDays: map['duration_days'] ?? map['durationDays'] ?? 1,
      budgetTier: map['budget_tier'] ?? map['budgetTier'] ?? 'budget',
      totalCost: (map['total_cost'] as num?)?.toDouble() ?? (map['totalCost'] as num?)?.toDouble() ?? 0.0,
      checkpoints: checkpointsRaw.map((e) => Checkpoint.fromMap(Map<String, dynamic>.from(e))).toList(),
      isValid: map['is_valid'] ?? map['isValid'] ?? true,
      validationErrors: List<String>.from(map['validation_errors'] ?? map['validationErrors'] ?? []),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'destination': destination,
      'duration_days': durationDays,
      'budget_tier': budgetTier,
      'total_cost': totalCost,
      'checkpoints': checkpoints.map((e) => e.toMap()).toList(),
      'is_valid': isValid,
      'validation_errors': validationErrors,
    };
  }
}
