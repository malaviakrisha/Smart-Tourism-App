import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_tourism/models/booking_model.dart';
import 'package:smart_tourism/screens/artist/artist_booking_page.dart';
import 'package:smart_tourism/utils/plan_utils.dart';
import 'package:smart_tourism/widgets/booking_visit_dialog.dart';

class _LockedDemo implements ArtistDemoAccess {
  const _LockedDemo();
  @override
  bool isActive(String uid) => false;
  @override
  Future<void> activate(String uid) => throw UnsupportedError('Fixture only');
  @override
  Stream<bool> watch(String uid) => const Stream.empty();
}

void main() {
  test(
    'a date stays a civil day without a clock time or time zone conversion',
    () {
      for (final slot in BookingSlot.values) {
        final visit = BookingVisit(
          date: DateTime(2028, 2, 29, 23, 30),
          slot: slot,
        );
        expect(visit.toMap(), {
          'visitDate': '2028-02-29',
          'visitSlot': slot.name,
        });
        final copy = BookingVisit.fromMap(visit.toMap())!;
        expect(copy.dateKey, '2028-02-29');
        expect(copy.slot, slot);
        expect(copy.isBefore(DateTime(2028, 2, 29, 23, 59)), isFalse);
        expect(copy.isBefore(DateTime(2028, 3, 1, 0, 1)), isTrue);
      }
    },
  );

  test('legacy, partial, or invalid booking schedules are never guessed', () {
    const date = '2028-01-11';
    for (final data in <Map<String, dynamic>>[
      {},
      {'visitDate': date},
      {'visitSlot': 'afternoon'},
      {'visitDate': '2027-02-29', 'visitSlot': 'afternoon'},
      {'visitDate': '2028-04-31', 'visitSlot': 'afternoon'},
      {'visitDate': '2028-1-11', 'visitSlot': 'afternoon'},
      {'visitDate': '2028-01-11T10:30:00', 'visitSlot': 'afternoon'},
      {'visitDate': date, 'visitSlot': '9-10'},
    ]) {
      expect(Booking.fromMap('old', data).visit, isNull);
    }
  });

  testWidgets('traveller must choose a date and exactly one daypart', (
    tester,
  ) async {
    final selected = <BookingVisit>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                final result = await showDialog<BookingVisit>(
                  context: context,
                  builder: (_) => BookingVisitDialog(
                    shopName: 'Kochi Studio',
                    today: DateTime(2027, 1, 10),
                  ),
                );
                if (result != null) selected.add(result);
              },
              child: const Text('Request booking'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Request booking'));
    await tester.pumpAndSettle();
    final send = find.widgetWithText(FilledButton, 'Send request');
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    final choices = find.byType(ChoiceChip);
    expect(choices, findsNWidgets(3));
    expect(
      tester
          .widgetList<ChoiceChip>(choices)
          .map((chip) => (chip.label as Text).data),
      ['Morning', 'Afternoon', 'Evening'],
    );
    await tester.tap(find.text('Morning'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    await tester.tap(find.text('Morning'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('11'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    await tester.tap(find.text('Morning'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Evening'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<ChoiceChip>(choices)
          .where((chip) => chip.selected)
          .length,
      1,
    );
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(selected.single.toMap(), {
      'visitDate': '2027-01-11',
      'visitSlot': 'evening',
    });

    await tester.tap(find.text('Request booking'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(selected.length, 1);
  });

  testWidgets('booking list shows scheduled and legacy requests clearly', (
    tester,
  ) async {
    final rows = Stream.value([
      Booking.fromMap('new', {
        'shopName': 'Studio',
        'touristName': 'Traveller One',
        'status': 'pending',
        'visitDate': '2027-01-11',
        'visitSlot': 'afternoon',
      }),
      Booking.fromMap('old', {'shopName': 'Studio', 'status': 'pending'}),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: ArtistBookingsPage(
          artistId: 'artist-fixture',
          watchRequests: (uid) {
            expect(uid, 'artist-fixture');
            return rows;
          },
          demoAccess: const _LockedDemo(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Traveller: Traveller One'), findsOneWidget);
    expect(find.textContaining('January 11, 2027'), findsOneWidget);
    expect(find.textContaining('Afternoon'), findsOneWidget);
    expect(
      find.text('Visit date and time slot not specified.'),
      findsOneWidget,
    );
  });
}
