import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:smart_tourism/models/itinerary_item.dart';
import 'package:smart_tourism/screens/chatbot_page.dart';
import 'package:smart_tourism/services/trip_query.dart';

TripQuery query([
  String destination = 'Kerala',
  String tier = 'budget',
  int days = 3,
  List<String> interests = const [],
]) => TripQuery(
  destination: destination,
  budgetTier: tier,
  durationDays: days,
  interests: interests,
);

Map<String, dynamic> payload([String place = 'Kerala']) => {
  'catalogue_version': TripQuery.version,
  'destination': place,
  'duration_days': 3,
  'budget_tier': 'budget',
  'total_cost': 600.0,
  'is_valid': true,
  'validation_errors': [],
  'checkpoints': [
    {
      'id': 'cp_1',
      'name': place == 'Kerala' ? 'Fort Kochi' : 'Kedarnath Temple',
      'cost': 600,
      'latitude': 9.9658,
      'longitude': 76.2421,
      'recommended_hour': 'morning',
    },
  ],
};
TripResult result(String place, {bool cached = false}) =>
    (trip: Itinerary.fromMap('example', payload(place)), fromCache: cached);

void main() {
  final entries = <String, String>{};
  final start = DateTime.utc(2026, 12, 17);
  Future<TripResult> fetch(
    TripQuery q, {
    String uid = 'a',
    bool offline = false,
    int status = 200,
    Map<String, dynamic>? data,
    Duration offset = Duration.zero,
    bool Function()? current,
    Future<http.Response>? pending,
  }) => q.load(
    uid: uid,
    isCurrent: current ?? () => true,
    send: () async {
      if (offline) throw http.ClientException('unavailable');
      return pending ??
          Future.value(http.Response(jsonEncode(data ?? payload()), status));
    },
    read: (k) => entries[k],
    write: (k, v) async {
      entries[k] = v;
    },
    remove: (k) async {
      entries.remove(k);
    },
    now: () => start.add(offset),
  );
  setUp(entries.clear);
  test('blank destination rejected before lookup', () {
    expect(() => query('   '), throwsFormatException);
  });
  test(
    'only exact normalized request and current traveller get a saved plan',
    () async {
      final q = query(' Kerala ', 'budget', 3, ['Nature', 'leisure']);
      expect((await fetch(q)).fromCache, isFalse);
      expect(
        (await fetch(
          query('kerala', 'budget', 3, ['leisure', 'nature']),
          offline: true,
        )).fromCache,
        isTrue,
      );
      await expectLater(
        fetch(q, uid: 'b', offline: true),
        throwsA(isA<TripFailure>()),
      );
      for (final other in [
        query(),
        query('Kerala', 'budget', 4, q.interests),
        query('Kerala', 'moderate', 3, q.interests),
        query('Goa', 'budget', 3, q.interests),
      ]) {
        await expectLater(
          fetch(other, offline: true),
          throwsA(isA<TripFailure>()),
        );
      }
    },
  );
  test(
    'legacy, corrupt, future-dated and expired cache entries never appear',
    () async {
      final q = query();
      entries['kerala_budget_3'] = jsonEncode(payload('Uttarakhand'));
      await expectLater(fetch(q, offline: true), throwsA(isA<TripFailure>()));
      entries[q.keyFor('a')] = 'not json';
      await expectLater(fetch(q, offline: true), throwsA(isA<TripFailure>()));
      await fetch(q);
      for (final age in [
        const Duration(hours: 24),
        const Duration(seconds: -1),
      ]) {
        await expectLater(
          fetch(q, offline: true, offset: age),
          throwsA(isA<TripFailure>()),
        );
      }
    },
  );
  test('HTTP failures are never masked by the saved result', () async {
    await fetch(query());
    for (final code in [401, 403, 422, 500, 503]) {
      await expectLater(
        fetch(query(), status: code),
        throwsA(isA<TripFailure>()),
      );
    }
  });
  test('pre-fix and mismatched responses evict the previous result', () async {
    for (final invalid in [
      payload()..remove('catalogue_version'),
      payload('Uttarakhand'),
      payload()..['duration_days'] = 1,
      payload()..['budget_tier'] = 'luxury',
    ]) {
      await fetch(query());
      await expectLater(
        fetch(query(), data: invalid),
        throwsA(isA<TripFailure>()),
      );
      expect(entries, isEmpty);
    }
  });
  test(
    'no-match response cannot be cached or restore the previous result',
    () async {
      await fetch(query());
      final noMatch = payload()
        ..['checkpoints'] = []
        ..['is_valid'] = false
        ..['validation_errors'] = ['Not found'];
      expect((await fetch(query(), data: noMatch)).trip.isValid, isFalse);
      expect(entries, isEmpty);
      await expectLater(
        fetch(query(), offline: true),
        throwsA(isA<TripFailure>()),
      );
    },
  );
  test(
    'late completion after an account or form change cannot write the cache',
    () async {
      var current = true;
      final pending = Completer<http.Response>();
      final future = fetch(
        query(),
        current: () => current,
        pending: pending.future,
      );
      current = false;
      pending.complete(http.Response(jsonEncode(payload()), 200));
      await expectLater(future, throwsStateError);
      expect(entries, isEmpty);
    },
  );

  final button = find.text('Generate Route Itinerary');
  Future<void> generate(WidgetTester tester) async {
    await tester.pump();
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
  }

  Future<void> edit(WidgetTester tester, String value) async {
    final field = find.byType(TextField);
    await tester.pump();
    await tester.ensureVisible(field);
    await tester.pump();
    await tester.enterText(field, value);
    await tester.pump();
  }

  Future<void> show(WidgetTester tester, TripLookup lookup) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: ChatbotPage(lookup: lookup)));
  }

  testWidgets('empty and whitespace submissions never default to Uttarakhand', (
    tester,
  ) async {
    var calls = 0;
    await show(tester, (q, _) async {
      calls++;
      return result(q.destination);
    });
    await generate(tester);
    await tester.pumpAndSettle();
    expect(find.text('Enter a destination.'), findsOneWidget);
    await edit(tester, '  ');
    await generate(tester);
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(find.textContaining('Uttarakhand'), findsNothing);
  });
  testWidgets('editing blank clears the result and reopening starts clean', (
    tester,
  ) async {
    await show(tester, (q, _) async => result(q.destination, cached: true));
    await edit(tester, '  Kerala ');
    await generate(tester);
    await tester.pumpAndSettle();
    expect(find.text('Trip to Kerala'), findsOneWidget);
    expect(find.textContaining('Saved copy'), findsOneWidget);
    await edit(tester, '');
    await tester.pumpAndSettle();
    expect(find.text('Trip to Kerala'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const MaterialApp(home: ChatbotPage()));
    expect(find.textContaining('Saved copy'), findsNothing);
    expect(find.textContaining('Uttarakhand'), findsNothing);
  });
  testWidgets('a late response cannot replace a newer destination', (
    tester,
  ) async {
    final old = Completer<TripResult>();
    await show(
      tester,
      (q, _) async =>
          q.destination == 'Uttarakhand' ? old.future : result(q.destination),
    );
    await edit(tester, 'Uttarakhand');
    await generate(tester);
    await tester.pump();
    await edit(tester, 'Kerala');
    await tester.pump();
    await generate(tester);
    await tester.pumpAndSettle();
    old.complete(result('Uttarakhand'));
    await tester.pumpAndSettle();
    expect(find.text('Trip to Kerala'), findsOneWidget);
    expect(find.textContaining('Uttarakhand'), findsNothing);
  });
  testWidgets('offline miss is a message, not a saved route', (tester) async {
    await show(
      tester,
      (q, _) async => throw const TripFailure('No saved trip.'),
    );
    await edit(tester, 'Kerala');
    await generate(tester);
    await tester.pumpAndSettle();
    expect(find.text('No saved trip.'), findsOneWidget);
    expect(find.textContaining('Saved copy'), findsNothing);
    expect(find.textContaining('Trip to '), findsNothing);
  });

  testWidgets('an earlier failure cannot stop the newer lookup', (
    tester,
  ) async {
    final first = Completer<TripResult>();
    final second = Completer<TripResult>();
    await show(
      tester,
      (q, _) => q.destination == 'Goa' ? first.future : second.future,
    );
    await edit(tester, 'Goa');
    await generate(tester);
    await tester.pump();
    await edit(tester, 'Kerala');
    await tester.pump();
    await generate(tester);
    await tester.pump();
    first.completeError(const TripFailure('Old lookup failed'));
    await tester.pump();
    expect(find.text('Old lookup failed'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    second.complete(result('Kerala'));
    await tester.pumpAndSettle();
    expect(find.text('Trip to Kerala'), findsOneWidget);
  });
  testWidgets('changing tier or duration clears the previous result', (
    tester,
  ) async {
    await show(tester, (q, _) async => result(q.destination));
    await edit(tester, 'Kerala');
    for (final (old, change) in [
      ('Budget', 'Moderate'),
      ('3 Days', '4 Days'),
    ]) {
      await generate(tester);
      await tester.pumpAndSettle();
      expect(find.text('Trip to Kerala'), findsOneWidget);
      final tierOrDays = old == 'Budget'
          ? find.byType(DropdownButtonFormField<String>)
          : find.byType(DropdownButtonFormField<int>);
      await tester.ensureVisible(tierOrDays);
      await tester.pump();
      await tester.tap(tierOrDays);
      await tester.pumpAndSettle();
      await tester.tap(find.text(change).last);
      await tester.pumpAndSettle();
      expect(find.text('Trip to Kerala'), findsNothing);
    }
  });
  testWidgets('a phone keyboard and a long destination fit the search', (
    tester,
  ) async {
    await show(tester, (q, _) async => result(q.destination));
    tester.view.viewInsets = const FakeViewPadding(bottom: 335);
    addTearDown(tester.view.resetViewInsets);
    final text = 'a' * 100;
    await edit(tester, text);
    await tester.pumpAndSettle();
    await tester.ensureVisible(button);
    await generate(tester);
    await tester.pumpAndSettle();
    expect(find.text('Trip to $text'), findsOneWidget);
    await edit(tester, '${text}a');
    await tester.ensureVisible(button);
    await generate(tester);
    await tester.pumpAndSettle();
    expect(find.text('Use 100 characters or fewer.'), findsOneWidget);
    expect(find.textContaining('Trip to '), findsNothing);
  });
}
