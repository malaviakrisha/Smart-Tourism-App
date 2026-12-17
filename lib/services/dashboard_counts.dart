import 'package:cloud_firestore/cloud_firestore.dart';

enum DashboardMetric {
  users('Accounts', 'users'),
  travellers('Travellers', 'users', role: 'tourist'),
  artists('Artists', 'users', role: 'artist'),
  shops('Shops', 'marketplace'),
  trips('Trips', 'itineraries'),
  responses('Responses', 'feedback_answers'),
  recentTrips('New trips', 'itineraries', recent: true),
  recentResponses('New responses', 'feedback_answers', recent: true);

  const DashboardMetric(
    this.title,
    this.collection, {
    this.role,
    this.recent = false,
  });
  final String title, collection;
  final String? role;
  final bool recent;
}

class CountRequest {
  CountRequest(this.metric, DateTime now)
    : until = metric.recent ? now.toUtc() : null,
      from = metric.recent
          ? now.toUtc().subtract(const Duration(days: 7))
          : null;

  final DashboardMetric metric;
  final DateTime? from, until;
}

typedef CountReader = Future<int> Function(CountRequest request);

/// Eight aggregate requests per explicit refresh, no profile or trip downloads.
Future<int> readDashboardCount(CountRequest request) async {
  final metric = request.metric;
  Query<Map<String, dynamic>> query = FirebaseFirestore.instance.collection(
    metric.collection,
  );
  if (metric.role != null) query = query.where('role', isEqualTo: metric.role);
  if (metric.recent) {
    query = query.where(
      'createdAt',
      isGreaterThanOrEqualTo: Timestamp.fromDate(request.from!),
      isLessThan: Timestamp.fromDate(request.until!),
    );
  }
  final count = (await query.count().get()).count;
  if (count == null) throw StateError('Missing aggregate result');
  return count;
}

class DashboardCounts {
  DashboardCounts._(this.values, this.asOf);
  final Map<DashboardMetric, int> values;
  final DateTime asOf;

  int operator [](DashboardMetric metric) => values[metric]!;
  bool get empty => values.values.every((total) => total == 0);

  static Future<DashboardCounts> load(CountReader read, DateTime now) async {
    final pairs = await Future.wait(
      DashboardMetric.values.map((metric) async {
        final count = await read(CountRequest(metric, now));
        if (count < 0) throw StateError('Invalid aggregate result');
        return MapEntry(metric, count);
      }),
    );
    return DashboardCounts._(Map.fromEntries(pairs), now);
  }
}
