import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_tourism/models/trip_stop.dart';
import 'package:smart_tourism/screens/maps/itinerary_map_page.dart';
import 'package:smart_tourism/services/destination_suggestions.dart';

void main() {
  test(
    'suggests a region and qualified cities without accepting unknown places',
    () {
      expect(suggestDestination('ker').first.region, 'Kerala');
      expect(
        suggestDestination('Munn, Ker').map(selectedDestination),
        contains('Munnar, Kerala'),
      );
      expect(suggestDestination('Atlantis'), isEmpty);
    },
  );

  test('sorts old and new times by day and time; preserves paise', () {
    final early = TripStop.saved('a', {
      'shopName': 'Morning Stop',
      'day': 1,
      'timeSlot': 'morning',
      'price': 199.50,
    });
    final late = TripStop.saved('b', {
      'shopName': 'Afternoon Stop',
      'day': 1,
      'timeSlot': '14:00 - 16:00',
      'price': 1200,
    });
    const next = TripStop(
      id: 'c',
      name: 'Second day',
      day: 2,
      timeSlot: '09:00 - 11:00',
    );
    expect(TripStop.inOrder([next, late, early]), [early, late, next]);
    expect(TripStop.total([early, late]), 1399.5);
    expect(formatTripPrice(TripStop.total([early, late])), '₹1,399.50');
    expect(formatTripPrice(130000), '₹1,30,000');
  });

  testWidgets(
    'a tile failure leaves sorted stops and handles repeated or missing coordinates',
    (tester) async {
      const stops = [
        TripStop(
          id: 'a',
          name: 'Afternoon',
          day: 1,
          daypart: 'afternoon',
          latitude: 9,
          longitude: 76,
        ),
        TripStop(
          id: 'b',
          name: 'Morning',
          day: 1,
          daypart: 'morning',
          latitude: 9,
          longitude: 76,
        ),
        TripStop(id: 'c', name: 'Unmapped', day: 2, latitude: 0, longitude: 0),
      ];
      late VoidCallback failTiles;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RouteMapContent(
              stops: stops,
              tiles: (_, failure) {
                failTiles = failure;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      failTiles();
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('tiles could not load'), findsOneWidget);
      expect(find.textContaining('No map location'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Morning')).dy,
        lessThan(tester.getTopLeft(find.text('Afternoon')).dy),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('with no coordinates we still show the complete stop list', (
    tester,
  ) async {
    var tileCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RouteMapContent(
            stops: const [TripStop(id: 'a', name: 'Unmapped')],
            tiles: (ctx, fail) {
              tileCalls++;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    expect(tileCalls, isZero);
    expect(find.text('Unmapped'), findsOneWidget);
  });
}
