import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:latlong2/latlong.dart';
import 'package:smart_tourism/models/booking_model.dart';
import 'package:smart_tourism/models/shop_model.dart';
import 'package:smart_tourism/screens/artist/add_shop_page.dart';
import 'package:smart_tourism/screens/artist/artist_payment_page.dart';
import 'package:smart_tourism/screens/artist/shop_details_page.dart';
import 'package:smart_tourism/screens/marketplace_page.dart';
import 'package:smart_tourism/utils/plan_utils.dart';
import 'package:smart_tourism/widgets/booking_list.dart';

Shop shop(String id, Map<String, dynamic> fields) => Shop.fromMap(id, fields);

class MemoryAccess implements ArtistDemoAccess {
  final accounts = <String>{};
  final changes = StreamController<String>.broadcast();

  @override
  bool isActive(String uid) => accounts.contains(uid);

  @override
  Future<void> activate(String uid) async {
    accounts.add(uid);
    changes.add(uid);
  }

  @override
  Stream<bool> watch(String uid) => changes.stream
      .where((changed) => changed == uid)
      .map((_) => isActive(uid));
}

void main() {
  final shops = [
    shop('a', {'name': 'Kavi Studio', 'category': 'Textiles', 'price': 199.50}),
    shop('b', {
      'name': 'Kavi Pottery',
      'category': 'Ceramics',
      'price': 199.25,
    }),
    shop('c', {'name': 'Unpriced', 'category': 'ceramics'}),
  ];

  test('live categories, case-insensitive name, and stable paise sorting', () {
    expect(shopCategories(shops), ['Ceramics', 'Textiles']);
    expect(
      searchShops(
        shops,
        search: ' KAVI ',
        category: 'ceramics',
      ).map((s) => s.id),
      ['b'],
    );
    expect(searchShops(shops, sort: ShopSort.lowPrice).map((s) => s.id), [
      'b',
      'a',
      'c',
    ]);
    expect(searchShops(shops, sort: ShopSort.highPrice).map((s) => s.id), [
      'a',
      'b',
      'c',
    ]);
    expect(shopPriceLabel(shops.first.price), '₹199.50');
    expect(shopPriceLabel(shops.last.price), 'Price not listed');
  });

  test(
    'bad legacy values do not crash and invalid prices cannot become zero',
    () {
      final invalid = shop('gone', {
        'price': 'broken',
        'name': false,
        'latitude': 100,
        'longitude': 12,
      });
      expect(invalid.name, 'Unnamed shop');
      expect(invalid.hasLocation, isFalse);
      expect(invalid.price, isNull);
      for (final price in ['', 'NaN', 'Infinity', '-1', '10000001', 'ten']) {
        expect(shopPrice(price), isNull);
      }
      expect(shopPrice('0'), 0);
      expect(shopPrice('199.50'), 199.50);
    },
  );

  test('only the assigned artist can decide a pending request', () {
    Booking booking(String status) => Booking.fromMap('id', {
      'artistId': 'artist',
      'touristId': 'tourist',
      'status': status,
      'artistContact': {'name': 'Artist', 'email': 'artist@example.invalid'},
    });
    expect(booking('pending').canRespond('artist'), isTrue);
    expect(booking('pending').canRespond('other'), isFalse);
    expect(booking('accepted').canRespond('artist'), isFalse);
    expect(booking('accepted').canShowArtistContact('other'), isFalse);
    expect(booking('accepted').canShowArtistContact('tourist'), isTrue);
    expect(booking('pending').artistEmail, isEmpty);
    expect(booking('pending').createdAt, isNull);
    expect(
      Booking.activeStatus([booking('pending'), booking('accepted')]),
      'accepted',
    );
    expect(Booking.activeStatus([booking('rejected')]), isNull);
  });

  test('same request attempt shares its document ID across clients', () {
    final first = Booking.requestId('traveller', 'shop', 0);
    expect(Booking.requestId('traveller', 'shop', 0), first);
    expect(Booking.requestId('traveller', 'shop', 1), isNot(first));
    expect(Booking.requestId('other', 'shop', 0), isNot(first));
    expect(Booking.requestId('traveller', 'other', 0), isNot(first));
  });

  testWidgets(
    'marketplace filters restore the list and missing photos have placeholders',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MarketplacePage(
            role: 'tourist',
            watchListings: () => Stream.value(shops),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Kavi Studio'), findsOneWidget);
      expect(find.byIcon(Icons.storefront_outlined), findsWidgets);
      await tester.enterText(find.byType(TextField), 'pottery');
      await tester.pumpAndSettle();
      expect(find.text('Kavi Studio'), findsNothing);
      expect(find.text('Kavi Pottery'), findsOneWidget);
      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();
      expect(find.text('Kavi Studio'), findsOneWidget);
    },
  );

  testWidgets('a shop disappearing while open shows an unavailable state', (
    tester,
  ) async {
    final stream = StreamController<Shop?>();
    addTearDown(stream.close);
    await tester.pumpWidget(
      MaterialApp(
        home: ShopDetailsPage(shopId: 'a', watchListing: () => stream.stream),
      ),
    );
    expect(find.bySemanticsLabel('Loading shop'), findsOneWidget);
    stream.add(shops.first);
    await tester.pumpAndSettle();
    expect(find.text('Kavi Studio'), findsOneWidget);
    stream.add(null);
    await tester.pumpAndSettle();
    expect(find.text('This shop is no longer available.'), findsOneWidget);
  });

  testWidgets('booking list handles loading, empty and denied reads', (
    tester,
  ) async {
    final stream = StreamController<List<Booking>>();
    addTearDown(stream.close);
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BookingList(
            stream: stream.stream,
            empty: 'Nothing booked',
            onRetry: () => retries++,
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Loading bookings'), findsOneWidget);
    stream.add([]);
    await tester.pumpAndSettle();
    expect(find.text('Nothing booked'), findsOneWidget);
    stream.addError(StateError('denied'));
    await tester.pumpAndSettle();
    expect(find.text('Could not load bookings.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
  });

  group('local demo and listing flow', () {
    late MemoryAccess access;
    setUp(() => access = MemoryAccess());
    tearDown(() => access.changes.close());

    test('Hive stores a demo flag only, scoped to artist', () async {
      final temp = await Directory.systemTemp.createTemp('smart-tourism-demo-');
      final box = await Hive.openBox<dynamic>('demo', path: temp.path);
      try {
        final own = ArtistDemoAccess(box);
        await own.activate('a');
        expect(own.isActive('a'), isTrue);
        expect(own.isActive('b'), isFalse);
        expect(box.keys.single, ArtistDemoAccess.keyFor('a'));
        expect(box.values.single, true);
      } finally {
        await box.close();
        await temp.delete(recursive: true);
      }
    });

    testWidgets(
      'click unlocks only the active artist and never records payment',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: ArtistPaymentPage(artistId: 'a', access: access),
          ),
        );
        expect(access.isActive('a'), isFalse);
        await tester.tap(find.text('Simulate payment'));
        await tester.pumpAndSettle();
        expect(find.text('Demo access active'), findsOneWidget);
        expect(access.isActive('a'), isTrue);
        expect(access.isActive('b'), isFalse);
        expect(access.accounts, {'a'});
      },
    );

    testWidgets(
      'locked form does not publish; invalid input does not save; first pin resets',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 1020);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final saved = <Shop>[];
        Future<void> show() => tester.pumpWidget(
          MaterialApp(
            home: AddShopPage(
              artistId: 'a',
              access: access,
              chooseLocation: () async => LatLng(10, 76),
              saveListing: (shop) async {
                saved.add(shop);
              },
            ),
          ),
        );
        await show();
        expect(find.text('Demo access is locked'), findsOneWidget);
        expect(saved, isEmpty);
        await access.activate('a');
        await tester.pumpAndSettle();
        // The same artist screen receives the local unlock, without a reload.
        expect(find.text('Shop information'), findsOneWidget);
        final submit = find.text('List shop');
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(saved, isEmpty);
        expect(find.text('Pick a shop location.'), findsOneWidget);

        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), 'River Studio');
        await tester.enterText(fields.at(1), 'Handloom');
        await tester.enterText(fields.at(2), 'Locally woven goods');
        await tester.enterText(fields.at(3), '199.50');
        final pin = find.text('Pick shop location');
        await tester.ensureVisible(pin);
        await tester.tap(pin);
        await tester.pumpAndSettle();
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(saved.single.price, 199.50);
        expect(saved.single.latitude, 10);
        expect(saved.single.imageThumbnail, isNull);
        expect(find.text('Pick shop location'), findsOneWidget);
        expect(find.text('Shop listed.'), findsOneWidget);
      },
    );
  });
}
