import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_tourism/screens/admin/admin_dashboard_page.dart';
import 'package:smart_tourism/screens/admin/admin_feedback_answers_page.dart';
import 'package:smart_tourism/screens/admin/admin_feedback_questions_page.dart';
import 'package:smart_tourism/screens/profile_page.dart';
import 'package:smart_tourism/services/dashboard_counts.dart';
import 'package:smart_tourism/services/feedback_store.dart';
import 'package:smart_tourism/services/profile_store.dart';
import 'package:smart_tourism/utils/app_theme.dart';
import 'package:smart_tourism/widgets/bottom_nav.dart';
import 'package:smart_tourism/widgets/feedback_form.dart';
import 'package:smart_tourism/widgets/role_home.dart';

Future<void> _show(
  WidgetTester tester,
  Widget page, {
  double width = 390,
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 844);
  addTearDown(() {
    tester.view.resetDevicePixelRatio();
    tester.view.resetPhysicalSize();
  });
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: page,
    ),
  );
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

const _member = AccountProfile(
  uid: 'a',
  name: 'Devika',
  email: 'devika@example.test',
  phone: '9999999999',
  role: 'tourist',
);

class _Profile implements ProfileStore {
  @override
  String? currentUid = 'a';
  final changes = StreamController<String?>.broadcast();
  @override
  Stream<String?> get accountChanges => changes.stream;
  bool offline = false;
  int reads = 0;
  AccountProfile? lastWrite;
  Completer<AccountProfile>? pending;

  @override
  Future<AccountProfile> load(String uid) async {
    reads++;
    if (offline) throw StateError('offline');
    return pending == null ? _member : await pending!.future;
  }

  @override
  Future<void> save(AccountProfile profile) async {
    if (offline) throw StateError('offline');
    lastWrite = profile;
  }

  @override
  Future<void> signOut() async {
    currentUid = null;
    changes.add(null);
  }
}

const _question = SurveyQuestion('q1', 'How was your trip?', active: true);

class _Survey implements FeedbackStore {
  @override
  String? currentUid = 'a';
  bool failWrite = false;
  bool failRead = false;
  bool disabled = false;
  List<SurveyQuestion> items = [_question];
  List<SurveyReply> saved = [];
  String? added;
  bool? toggled;
  int? requestedLimit;

  @override
  Stream<List<SurveyQuestion>> questions({required bool activeOnly}) => failRead
      ? Stream.error(StateError('offline'))
      : Stream.value(
          items.where((question) => !activeOnly || question.available).toList(),
        );

  @override
  Future<void> submit({
    required String uid,
    required String role,
    required SurveyQuestion question,
    required int rating,
    required String comment,
  }) async {
    if (failWrite) throw StateError('offline');
    if (disabled) throw const QuestionUnavailable();
    if (uid != currentUid) throw StateError('session changed');
    saved.add(
      SurveyReply(
        questionId: question.id,
        role: role,
        comment: comment,
        rating: rating,
        name: 'Member',
      ),
    );
  }

  @override
  Future<void> addQuestion(String text) async {
    if (failWrite) throw StateError('offline');
    added = text;
  }

  @override
  Future<void> setActive(String id, bool active) async {
    if (failWrite) throw StateError('offline');
    toggled = active;
  }

  @override
  Stream<List<SurveyReply>> replies(String questionId, {required int limit}) {
    requestedLimit = limit;
    return Stream.value(saved);
  }
}

void main() {
  for (final role in TravelRole.values) {
    testWidgets(
      '${role.name}: one role route, selected tab, one Back at 320 px',
      (tester) async {
        final opened = <HomeTab>[];
        await _show(
          tester,
          RoleHome(
            role: role,
            sectionBuilder: (actualRole, tab) {
              expect(actualRole, role);
              opened.add(tab);
              return Scaffold(
                appBar: AppBar(),
                body: Text('Showing ${tab.name}'),
              );
            },
          ),
          width: 320,
          scale: 1.6,
        );
        expect(find.byTooltip('My profile'), findsOneWidget);
        expect(
          find.text(switch (role) {
            TravelRole.tourist => 'Plan a trip',
            TravelRole.artist => 'My shops',
            TravelRole.admin => 'Open dashboard',
          }),
          findsOneWidget,
        );
        expect(opened, isEmpty);
        final tabs = BottomNavBar.tabsFor(role);
        for (final tab in tabs.skip(1)) {
          await _tap(tester, find.byKey(ValueKey('tab-${tab.name}')));
          expect(find.text('Showing ${tab.name}'), findsOneWidget);
          expect(
            tester
                .widget<NavigationBar>(find.byType(NavigationBar))
                .selectedIndex,
            tabs.indexOf(tab),
          );
          await _tap(tester, find.byKey(ValueKey('tab-${tab.name}')));
        }
        expect(opened, tabs.skip(1).toList());
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          0,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'profile retries a read and save with long input intact, then updates immediately',
    (tester) async {
      final store = _Profile()..offline = true;
      addTearDown(store.changes.close);
      await _show(tester, ProfilePage(store: store), width: 320, scale: 1.4);
      await tester.pumpAndSettle();
      store.offline = false;
      await _tap(tester, find.text('Retry'));
      expect(find.text('Devika'), findsOneWidget);
      await _tap(tester, find.text('Edit profile'));
      final name = 'A' * 90;
      await tester.enterText(find.byType(TextFormField).first, name);
      store.offline = true;
      await _tap(tester, find.text('Save changes'));
      expect(find.text(name), findsOneWidget);
      expect(store.lastWrite, isNull);
      store.offline = false;
      await _tap(tester, find.text('Retry save'));
      expect(find.text(name), findsOneWidget);
      expect(store.lastWrite!.editableFields, {
        'name': name,
        'phone': '9999999999',
      });
      expect(store.reads, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'signing out while profile loads cannot display a late response',
    (tester) async {
      final store = _Profile()..pending = Completer<AccountProfile>();
      addTearDown(store.changes.close);
      await _show(tester, ProfilePage(store: store));
      await store.signOut();
      await tester.pump();
      store.pending!.complete(_member);
      await tester.pumpAndSettle();
      expect(find.text('Devika'), findsNothing);
      expect(find.text('Sign in to view your profile.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'profile validation blocks blanks and bad numbers but supports international separators',
    () {
      expect(AccountProfile.validateName('   '), isNotNull);
      expect(AccountProfile.validateName('N' * 101), isNotNull);
      expect(AccountProfile.validatePhone('invalid phone'), isNotNull);
      expect(AccountProfile.validatePhone('+91 99999 99999'), isNull);
      expect(AccountProfile.validatePhone(''), isNull);
    },
  );

  for (final role in ['artist', 'tourist']) {
    testWidgets(
      '$role: feedback requires both fields, survives failure, and sends once',
      (tester) async {
        final store = _Survey();
        await _show(
          tester,
          FeedbackForm(role: role, store: store),
          width: 320,
          scale: 1.2,
        );
        await tester.pumpAndSettle();
        await _tap(tester, find.text('Send feedback'));
        expect(find.text('Choose a rating from 1 to 5.'), findsOneWidget);
        await _tap(tester, find.byTooltip('Rate 4 out of 5'));
        await _tap(tester, find.text('Send feedback'));
        expect(find.text('Add a comment before sending.'), findsOneWidget);
        expect(store.saved, isEmpty);
        await tester.enterText(
          find.byType(TextFormField),
          '  Enjoyed Munnar.  ',
        );
        store.failWrite = true;
        await _tap(tester, find.text('Send feedback'));
        expect(find.text('  Enjoyed Munnar.  '), findsOneWidget);
        expect(store.saved, isEmpty);
        store.failWrite = false;
        await _tap(tester, find.text('Send feedback'));
        expect(store.saved.single.questionId, 'q1');
        expect(store.saved.single.role, role);
        expect(store.saved.single.rating, 4);
        expect(store.saved.single.comment, 'Enjoyed Munnar.');
        expect(find.text('Thanks, your feedback was sent.'), findsOneWidget);
        expect(find.text('Send feedback'), findsNothing);
      },
    );
  }

  testWidgets(
    'a deactivated question cannot falsely show a successful submission',
    (tester) async {
      final store = _Survey()..failRead = true;
      await _show(tester, FeedbackForm(role: 'artist', store: store));
      await tester.pumpAndSettle();
      store.failRead = false;
      await _tap(tester, find.text('Retry'));
      await _tap(tester, find.byTooltip('Rate 3 out of 5'));
      await tester.enterText(find.byType(TextFormField), 'Good trip');
      store.disabled = true;
      await _tap(tester, find.text('Send feedback'));
      expect(store.saved, isEmpty);
      expect(
        find.text('This question is no longer available.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('admin validates question, retains failed draft and can pause', (
    tester,
  ) async {
    final store = _Survey();
    await _show(tester, AdminFeedbackQuestionsPage(store: store), width: 320);
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('Add question'));
    await _tap(tester, find.text('Add'));
    expect(find.text('Enter a question.'), findsOneWidget);
    expect(store.added, isNull);
    store.failWrite = true;
    await tester.enterText(find.byType(TextFormField), '  How was the map?  ');
    await _tap(tester, find.text('Add'));
    expect(find.text('Couldn’t add the question. Try again.'), findsOneWidget);
    store.failWrite = false;
    await _tap(tester, find.text('Add'));
    expect(store.added, 'How was the map?');
    await _tap(tester, find.byType(Switch));
    expect(store.toggled, isFalse);
  });

  testWidgets(
    'legacy answers use safe defaults and never show another question’s response',
    (tester) async {
      final store = _Survey()
        ..saved = [
          SurveyReply.fromData({
            'questionId': 'q1',
            'userRole': 'artist',
            'answer': 'Great!',
            'rating': 99,
          }),
          SurveyReply.fromData({'questionId': 'q2', 'answer': 'Unrelated'}),
        ];
      await _show(
        tester,
        AdminFeedbackAnswersPage(
          questionId: 'q1',
          questionText: 'A long question. ' * 16,
          store: store,
        ),
        width: 320,
        scale: 1.4,
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('No rating'), 160);
      expect(find.text('Great!'), findsOneWidget);
      expect(find.text('Unrelated'), findsNothing);
      expect(store.requestedLimit, 31);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'dashboard uses eight counts and a 168-hour, half-open UTC window',
    () async {
      final now = DateTime.utc(2026, 12, 18, 9);
      final rows = [
        now.subtract(const Duration(days: 7)),
        now.subtract(const Duration(days: 8)),
        now,
        now.subtract(const Duration(seconds: 1)),
      ];
      final seen = <DashboardMetric>{};
      final result = await DashboardCounts.load((req) async {
        expect(seen.add(req.metric), isTrue);
        if (!req.metric.recent) return rows.length;
        expect(req.from, now.subtract(const Duration(days: 7)));
        expect(req.until, now);
        return rows
            .where((d) => !d.isBefore(req.from!) && d.isBefore(req.until!))
            .length;
      }, now);
      expect(result[DashboardMetric.recentTrips], 2);
      expect(result[DashboardMetric.responses], 4);
      expect(DashboardMetric.travellers.role, 'tourist');
      expect(DashboardMetric.shops.collection, 'marketplace');
      expect(seen.length, 8);
    },
  );

  testWidgets(
    'dashboard uses one bounded refresh, empty and retry states at 320 px',
    (tester) async {
      int reads = 0;
      bool offline = true;
      await _show(
        tester,
        AdminDashboardPage(
          read: (query) async {
            reads++;
            if (offline) throw StateError('offline');
            return 0;
          },
        ),
        width: 320,
        scale: 1.7,
      );
      await tester.pumpAndSettle();
      expect(reads, 8);
      expect(find.text('No activity yet.'), findsNothing);
      offline = false;
      await _tap(tester, find.text('Retry'));
      expect(reads, 16);
      expect(find.text('No activity yet.'), findsOneWidget);
      await tester.fling(find.byType(ListView), const Offset(0, -400), 950);
      await tester.pumpAndSettle();
      expect(reads, 16);
      expect(tester.takeException(), isNull);
    },
  );
}
