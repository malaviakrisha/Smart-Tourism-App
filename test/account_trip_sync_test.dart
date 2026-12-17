import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_tourism/services/india_regions.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_tourism/auth.dart';
import 'package:smart_tourism/models/itinerary_item.dart';
import 'package:smart_tourism/screens/login_register_page.dart';
import 'package:smart_tourism/screens/user/itinerary/create_itinerary_page.dart';
import 'package:smart_tourism/services/backend_auth_service.dart';
import 'package:smart_tourism/services/trip_query.dart';
import 'package:smart_tourism/services/trip_save_queue.dart';
import 'package:smart_tourism/widget_tree.dart';

class _FixtureAuth extends AuthService {
  String? sentPassword;
  @override
  Future<String?> signIn({
    required String email,
    required String password,
  }) async {
    sentPassword = password;
    return 'Sign-in unavailable';
  }
}

String _session(String uid, DateTime now) {
  final data = jsonEncode({
    'sub': uid,
    'exp': now.millisecondsSinceEpoch ~/ 1000 + 60,
  });
  return 'fixture.${base64Url.encode(utf8.encode(data))}.local';
}

void main() {
  test(
    'uses a configurable development endpoint and requires HTTPS in release',
    () {
      expect(
        backendEndpoint('auth/login').toString(),
        'http://127.0.0.1:7860/api/v1/auth/login',
      );
      expect(
        backendEndpoint(
          'itinerary/query',
          address: 'http://10.0.2.2:7860/',
        ).toString(),
        'http://10.0.2.2:7860/api/v1/itinerary/query',
      );
      for (final address in [
        '',
        'http://example.org',
        'https://localhost',
        'https://name:pw@example.org',
      ]) {
        expect(
          () => backendEndpoint('auth/login', address: address, release: true),
          throwsA(isA<TripFailure>()),
        );
      }
      expect(
        backendEndpoint(
          'auth/login',
          address: 'https://example.org/',
          release: true,
        ).host,
        'example.org',
      );
    },
  );

  test(
    'nonpublic roles cannot enter registration, without touching Firebase',
    () async {
      expect(registrationRoles.keys, ['tourist', 'artist']);
      expect(
        await AuthService().signUp(
          email: 'person@example.org',
          password: 'local',
          role: 'admin',
          name: 'Sample',
          phone: '',
        ),
        isNotNull,
      );
      expect(profileError(role: 'tourist', name: '  ', phone: ''), isNotNull);
      expect(
        profileError(role: 'artist', name: 'Sam', phone: '123'),
        isNotNull,
      );
      expect(profileError(role: 'tourist', name: 'Sam', phone: ''), isNull);
    },
  );

  testWidgets(
    'sign-in preserves password spaces, public signup is scrollable at 320px',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final auth = _FixtureAuth();
      await tester.pumpWidget(
        MaterialApp(home: LoginRegisterPage(service: auth)),
      );
      await tester.enterText(find.byType(TextField).first, 'test@example.org');
      await tester.enterText(find.byType(TextField).last, '  sample  ');
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(auth.sentPassword, '  sample  ');
      expect(find.text('Sign-in unavailable'), findsOneWidget);
      await tester.ensureVisible(find.text('Create an account'));
      await tester.tap(find.text('Create an account'));
      await tester.pumpAndSettle();
      expect(find.text('Account type'), findsOneWidget);
      expect(find.text('Admin'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('late profile creation recovers without logging in again', (
    tester,
  ) async {
    final stream = StreamController<ProfileStatus>();
    addTearDown(stream.close);
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileGate(
          uid: 'alice',
          service: _FixtureAuth(),
          watch: (_) => stream.stream,
          home: (role) => Text('Home: $role'),
        ),
      ),
    );
    stream.add((exists: false, cached: false, role: null));
    await tester.pumpAndSettle();
    expect(find.text('Finish your profile'), findsOneWidget);
    stream.add((exists: true, cached: true, role: 'admin'));
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Home: admin'), findsNothing);
    stream.add((exists: true, cached: false, role: 'tourist'));
    await tester.pumpAndSettle();
    expect(find.text('Home: tourist'), findsOneWidget);
  });

  test(
    'exchange once on expiry, revoke on logout, never reuse across users',
    () async {
      var owner = 'alice';
      var time = DateTime.utc(2026);
      var exchanges = 0;
      var logouts = 0;
      String? latest;
      final sessions = BackendAuthService(
        uid: () => owner,
        now: () => time,
        firebaseToken: () async => 'firebase-$owner',
        client: MockClient((request) async {
          if (request.url.path.endsWith('/login')) {
            exchanges++;
            expect(
              jsonDecode(request.body)['firebase_token'],
              'firebase-$owner',
            );
            latest = _session(owner, time);
            return http.Response(jsonEncode({'token': latest}), 200);
          }
          if (request.url.path.endsWith('/logout')) logouts++;
          expect(request.headers['Authorization'], 'Bearer $latest');
          return http.Response('{}', 200);
        }),
      );
      Future<http.Response> search() =>
          sessions.postTrip(owner, {}, () => true);
      await Future.wait([search(), search()]);
      expect(exchanges, 1);
      time = time.add(const Duration(minutes: 2));
      await search();
      expect(exchanges, 2);
      await sessions.logout();
      expect(logouts, 1);
      owner = 'bob';
      await search();
      expect(exchanges, 3);
      owner = 'alice';
      await search();
      expect(exchanges, 4);
    },
  );

  test('only one refresh on a rejected response', () async {
    var calls = 0;
    final service = BackendAuthService(
      uid: () => 'alice',
      firebaseToken: () async => 'fixture',
      client: MockClient((request) async {
        calls++;
        if (request.url.path.endsWith('/login')) {
          return http.Response(
            jsonEncode({'token': _session('alice', DateTime.now())}),
            200,
          );
        }
        return http.Response('{}', 401);
      }),
    );
    expect((await service.postTrip('alice', {}, () => true)).statusCode, 401);
    expect(calls, 4);
  });

  test(
    'outdated identity exchange is rejected before sending trip data',
    () async {
      var owner = 'alice';
      final service = BackendAuthService(
        uid: () => owner,
        firebaseToken: () async => 'fixture',
        client: MockClient((request) async {
          expect(request.url.path.endsWith('/login'), isTrue);
          owner = 'bob';
          return http.Response(
            jsonEncode({'token': _session('alice', DateTime.now())}),
            200,
          );
        }),
      );
      await expectLater(
        service.postTrip('alice', {}, () => true),
        throwsA(isA<TripFailure>()),
      );
    },
  );

  test(
    'failed cloud sync remains durable; two retries create one logical trip',
    () async {
      var owner = 'alice';
      final db = <String, String>{};
      final saved = <String, String>{};
      var calls = 0;
      final queue = TripSaveQueue(
        currentUid: () => owner,
        keys: () => db.keys,
        read: (k) => db[k],
        write: (k, v) async {
          db[k] = v;
        },
        remove: (k) async {
          db.remove(k);
        },
        save: (item) async {
          calls++;
          saved[item.id] = item.revision;
          if (calls == 1) throw TimeoutException('acknowledgement lost');
        },
      );
      final item = PendingTrip.create('alice', 'Weekend');
      await queue.enqueue(item);
      await queue.sync('alice');
      expect(queue.pending('alice').single.title, 'Weekend');
      owner = 'bob';
      expect(queue.pending('alice'), isEmpty);
      await queue.sync('bob');
      expect(calls, 1);
      await expectLater(queue.enqueue(item), throwsStateError);
      owner = 'alice';
      await Future.wait([queue.sync('alice'), queue.sync('alice')]);
      expect(calls, 2);
      expect(saved, {item.id: item.revision});
      expect(queue.pending('alice'), isEmpty);
    },
  );

  test(
    'generated records keep time, money, identity and owner without touching manual IDs',
    () {
      final request = TripQuery(
        destination: 'Kerala',
        budgetTier: 'budget',
        durationDays: 3,
      );
      final plan = Itinerary(
        id: request.keyFor('alice'),
        destination: 'Kerala',
        budgetTier: 'budget',
        durationDays: 3,
        totalCost: 199.50,
        isValid: true,
        validationErrors: const [],
        checkpoints: const [
          Checkpoint(
            id: 'cp1',
            name: 'Kochi',
            latitude: 9,
            longitude: 76,
            cost: 199.50,
            recommendedHour: 'morning',
            dayNumber: 3,
            timeSlot: '09:00–10:00',
          ),
        ],
      );
      final record = PendingTrip.create('alice', 'Kerala', plan: plan);
      expect(plan.id, isNot(request.keyFor('bob')));
      expect(PendingTrip.decode('bob', record.key, record.encode()), isNull);
      expect(PendingTrip.decode('alice', record.key, 'corrupt'), isNull);
      final decoded = PendingTrip.decode('alice', record.key, record.encode())!;
      expect(decoded.stopId(0), startsWith('planner_'));
      expect(decoded.generatedStop(0), containsPair('price', 199.50));
      expect(decoded.generatedStop(0), containsPair('day', 3));
      expect(decoded.generatedStop(0), containsPair('timeSlot', '09:00–10:00'));
      expect(decoded.generatedStop(0), containsPair('source', 'planner'));
    },
  );

  testWidgets('manual trip saving keeps input after a local write failure', (
    tester,
  ) async {
    var calls = 0;
    final index = (await tester.runAsync(IndiaRegionIndex.load))!;
    await tester.pumpWidget(
      MaterialApp(
        home: CreateItineraryPage(
          regions: () async => index,
          save: (name, region) async {
            expect(region, 'Goa');
            calls++;
            throw StateError('Storage offline');
          },
        ),
      ),
    );
    await tester.tap(find.text('Save trip'));
    await tester.pumpAndSettle();
    expect(calls, 0);
    await tester.enterText(find.byType(TextField), 'Goa in January');
    await tester.tap(find.text('Save trip'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Choose the state'), findsOneWidget);
    final field = find.byType(DropdownButtonFormField<String>);
    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Goa').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save trip'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('Goa in January'), findsOneWidget);
    expect(find.textContaining('Could not save this trip'), findsOneWidget);
  });
}
