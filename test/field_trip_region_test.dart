import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_tourism/screens/user/itinerary/select_itinerary_sheet.dart';
import 'package:smart_tourism/services/india_regions.dart';
import 'package:smart_tourism/services/trip_save_queue.dart';

const _kerala = (
  id: 'kerala-trip',
  data: <String, dynamic>{
    'title': 'Trip to Kerala',
    'source': 'planner',
    'region': 'Kerala',
    'durationDays': 3,
  },
);
const _karnataka = (
  id: 'karnataka-trip',
  data: <String, dynamic>{
    'title': 'Karnataka trip',
    'region': 'Karnataka',
    'durationDays': 3,
  },
);
const _unknown = (
  id: 'old-unknown',
  data: <String, dynamic>{'title': 'Kerala someday'},
);
const _keralaPin = <String, dynamic>{
  'name': 'Kochi fixture',
  'latitude': 10.049,
  'longitude': 76.328,
};
const _outsidePin = <String, dynamic>{
  'name': 'Jubilee Park (synthetic listing)',
  'latitude': 12.9716,
  'longitude': 77.5946,
  'location': 'Do not trust this free-text Kerala note to override the pin',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late IndiaRegionIndex index;
  setUpAll(() async {
    index = await IndiaRegionIndex.load();
  });

  test(
    'the bundled data resolves the two synthetic pins and rejects missing/outside pins',
    () {
      expect(index.regions, hasLength(36));
      expect(index.atPin(10.049, 76.328), 'Kerala');
      expect(index.atPin(12.9716, 77.5946), 'Karnataka');
      expect(index.atPin(22.805, 86.20), 'Jharkhand');
      expect(index.atPin(16.0, 70.0), isNull);
      expect(index.atPin(null, 76.0), isNull);
      expect(index.atPin(double.nan, double.infinity), isNull);
    },
  );

  test('same-state check blocks cross-state, unverified or moved pins', () {
    expect(index.permitsStop(_kerala.data, _keralaPin), isTrue);
    expect(index.permitsStop(_kerala.data, _outsidePin), isFalse);
    expect(index.permitsStop(_unknown.data, _keralaPin), isFalse);
    expect(index.permitsStop(_karnataka.data, _outsidePin), isTrue);
    expect(index.permitsStop(_kerala.data, {'latitude': 10.049}), isFalse);
  });

  test(
    'recover a legacy generated region from its catalogue destination, not a custom title',
    () {
      expect(
        index.tripRegion({
          'title': 'Trip to Munnar, Kerala, India',
          'source': 'planner',
        }),
        'Kerala',
      );
      expect(
        index.tripRegion({
          'title': 'Trip to Kerala',
          'budgetTier': 'budget',
          'durationDays': 3,
          'totalCost': 2300.0,
        }),
        'Kerala',
      );
      expect(index.tripRegion({'title': 'Trip to Kerala'}), isNull);
      expect(
        index.tripRegion({'title': 'Trip to India', 'source': 'planner'}),
        isNull,
      );
      expect(
        index.tripRegion({
          'title': 'Trip to Kerala',
          'source': 'planner',
          'region': 'unknown',
        }),
        isNull,
      );
    },
  );

  test('new manual-trip region survives the offline queue', () {
    final pending = PendingTrip.create(
      'traveller',
      'Weekend',
      region: 'Kerala',
    );
    expect(
      PendingTrip.decode('traveller', pending.key, pending.encode())?.region,
      'Kerala',
    );
    final old = PendingTrip.create('traveller', 'Older trip');
    expect(
      PendingTrip.decode('traveller', old.key, old.encode())?.region,
      isNull,
    );
  });

  Future<void> show(
    WidgetTester tester,
    Map<String, dynamic> pin,
    List<TripChoice> trips,
    FixtureStopWriter writer,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => SelectItinerarySheet(
                  shopId: 'synthetic-shop',
                  shopData: pin,
                  trips: Stream.value(trips),
                  writer: writer,
                  regions: () async => index,
                ),
              ),
              child: const Text('Open test listing'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open test listing'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'a Kerala trip cannot be selected from the out-of-state listing',
    (tester) async {
      var writes = 0;
      await show(tester, _outsidePin, [_kerala, _unknown], (trip, _, _) async {
        writes++;
      });
      expect(
        find.textContaining('No confirmed trips match Karnataka'),
        findsOneWidget,
      );
      expect(find.text('Trip to Kerala'), findsNothing);
      expect(find.text('Add shop'), findsNothing);
      expect(writes, 0);
    },
  );

  testWidgets('normal route opens and saves only the matching Kerala trip', (
    tester,
  ) async {
    final writes = <String>[];
    await show(tester, _keralaPin, [_kerala, _karnataka, _unknown], (
      trip,
      _,
      _,
    ) async {
      writes.add(trip);
    });
    expect(find.text('Showing trips in Kerala only.'), findsOneWidget);
    expect(find.text('Karnataka trip'), findsNothing);
    expect(
      find.textContaining('Older trips without a verifiable state'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Add shop'));
    await tester.pump();
    await tester.tap(find.text('Add shop'));
    await tester.pumpAndSettle();
    expect(writes, ['kerala-trip']);
  });

  testWidgets('an unverified location is not silently assigned a state', (
    tester,
  ) async {
    var writes = 0;
    await show(tester, const {'name': 'Missing pin'}, [_kerala], (
      trip,
      _,
      _,
    ) async {
      writes++;
    });
    expect(find.textContaining('state could not be verified'), findsOneWidget);
    expect(find.text('Add shop'), findsNothing);
    expect(writes, 0);
  });
}
