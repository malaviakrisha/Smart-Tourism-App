import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_tourism/main.dart';
import 'package:smart_tourism/models/itinerary_item.dart';
import 'package:smart_tourism/screens/chatbot_page.dart';
import 'package:smart_tourism/screens/maps/itinerary_map_page.dart';

void main() {
  testWidgets(
    'app shell opens the planner and maps an itinerary without saving it first',
    (tester) async {
      await tester.pumpWidget(
        MyApp(
          home: ChatbotPage(
            mapBuilder: (trip) => ItineraryMapPage.generated(
              itinerary: trip,
              tiles: (_, _) => const SizedBox.shrink(),
            ),
            lookup: (query, _) async => (
              fromCache: false,
              trip: Itinerary(
                id: 'local-fixture',
                destination: query.destination,
                durationDays: query.durationDays,
                budgetTier: query.budgetTier,
                totalCost: 199.5,
                isValid: true,
                validationErrors: const [],
                checkpoints: const [
                  Checkpoint(
                    id: 'kochi',
                    name: 'Fort Kochi',
                    latitude: 9.9658,
                    longitude: 76.2421,
                    cost: 199.5,
                    recommendedHour: 'morning',
                    dayNumber: 1,
                    timeSlot: '09:00 - 11:00',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.text('Plan a trip'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('trip-example-Kerala')));
      final plan = find.text('Generate Route Itinerary');
      await tester.ensureVisible(plan);
      await tester.tap(plan);
      await tester.pumpAndSettle();
      expect(find.text('Trip to Kerala'), findsOneWidget);
      expect(find.textContaining('₹199.50'), findsWidgets);
      final map = find.text('View stops on map');
      await tester.ensureVisible(map);
      await tester.pump();
      await tester.tap(map);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(ItineraryMapPage), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ItineraryMapPage),
          matching: find.text('Fort Kochi'),
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );
}
