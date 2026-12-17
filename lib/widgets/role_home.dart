import 'package:flutter/material.dart';

import '../screens/admin/admin_booking_page.dart';
import '../screens/admin/admin_dashboard_page.dart';
import '../screens/admin/admin_feedback_questions_page.dart';
import '../screens/artist/artist_booking_page.dart';
import '../screens/artist/artist_feedback_page.dart';
import '../screens/artist/artist_payment_page.dart';
import '../screens/chatbot_page.dart';
import '../screens/marketplace_page.dart';
import '../screens/user/itinerary/tourist_itinerary_page.dart';
import '../screens/user/tourist_booking_page.dart';
import '../screens/user/user_feedback_page.dart';
import 'bottom_nav.dart';
import 'top_navbar.dart';
import 'travel_landscape.dart';

typedef SectionBuilder = Widget Function(TravelRole role, HomeTab tab);

Widget _section(TravelRole role, HomeTab tab) => switch (tab) {
  HomeTab.home => throw StateError('Home is the root route'),
  HomeTab.trips => TouristItineraryPage(),
  HomeTab.shops => MarketplacePage(role: role.name),
  HomeTab.dashboard => const AdminDashboardPage(),
  HomeTab.bookings => switch (role) {
    TravelRole.tourist => TouristBookingsPage(),
    TravelRole.artist => ArtistBookingsPage(),
    TravelRole.admin => AdminBookingsPage(),
  },
  HomeTab.feedback => switch (role) {
    TravelRole.tourist => const UserFeedbackPage(),
    TravelRole.artist => const ArtistFeedbackPage(),
    TravelRole.admin => const AdminFeedbackQuestionsPage(),
  },
};

/// The authenticated root already resolved this role. Avoid a second Firestore
/// request and avoid building (or reading data for) inactive destinations.
class RoleHome extends StatelessWidget {
  const RoleHome({
    super.key,
    required this.role,
    this.sectionBuilder = _section,
  });

  final TravelRole role;
  final SectionBuilder sectionBuilder;

  void _open(BuildContext context, HomeTab tab) {
    if (tab == HomeTab.home || ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        settings: RouteSettings(name: '/${role.name}/${tab.name}'),
        builder: (_) => BottomNavBar.tabsFor(role).contains(tab)
            ? _SectionRoute(role: role, first: tab, builder: sectionBuilder)
            : sectionBuilder(role, tab),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (kicker, title, primary) = switch (role) {
      TravelRole.tourist => ('TRAVEL JOURNAL', 'Where to next?', 'Plan a trip'),
      TravelRole.artist => ('ARTIST STUDIO', 'Your local shop', 'My shops'),
      TravelRole.admin => (
        'ADMIN CENTRE',
        'Today’s overview',
        'Open dashboard',
      ),
    };
    void open(HomeTab tab) => _open(context, tab);
    void push(WidgetBuilder builder) {
      if (ModalRoute.of(context)?.isCurrent != false) {
        Navigator.push<void>(
          context,
          MaterialPageRoute<void>(builder: builder),
        );
      }
    }

    return Scaffold(
      appBar: const TopNavBar(),
      bottomNavigationBar: BottomNavBar(
        role: role,
        selected: HomeTab.home,
        onSelected: open,
      ),
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const ClipRRect(
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(24),
                        ),
                        child: TravelLandscape(),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              kicker,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: colors.primary,
                                letterSpacing: 1.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              title,
                              style: theme.textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                height: 1.1,
                              ),
                            ),
                            const SizedBox(height: 16),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(48, 52),
                              ),
                              onPressed: () => switch (role) {
                                TravelRole.tourist => push(
                                  (_) => const ChatbotPage(),
                                ),
                                TravelRole.artist => open(HomeTab.shops),
                                TravelRole.admin => open(HomeTab.dashboard),
                              },
                              child: Text(primary, textAlign: TextAlign.center),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (role == TravelRole.tourist)
                  _HomeLink(
                    icon: Icons.route_outlined,
                    label: 'My trips',
                    detail: 'Reopen a saved itinerary',
                    onTap: () => open(HomeTab.trips),
                  ),
                if (role == TravelRole.artist)
                  _HomeLink(
                    icon: Icons.event_note_outlined,
                    label: 'Booking requests',
                    detail: 'Check requests for your shop',
                    onTap: () => open(HomeTab.bookings),
                  )
                else
                  _HomeLink(
                    icon: Icons.storefront_outlined,
                    label: 'Marketplace',
                    detail: role == TravelRole.admin
                        ? 'Review local listings'
                        : 'Explore local shops',
                    onTap: () => open(HomeTab.shops),
                  ),
                if (role == TravelRole.artist)
                  _HomeLink(
                    icon: Icons.workspace_premium_outlined,
                    label: 'Demo access',
                    detail: 'Try artist tools without a charge',
                    onTap: () => push((_) => const ArtistPaymentPage()),
                  ),
                _HomeLink(
                  icon: Icons.rate_review_outlined,
                  label: role == TravelRole.admin
                      ? 'Manage feedback'
                      : 'Share feedback',
                  detail: role == TravelRole.admin
                      ? 'Questions and responses'
                      : 'Tell us about your experience',
                  onTap: () => open(HomeTab.feedback),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Keep a single route above Home; switching sections cannot stack extra copies.
/// The native back gesture and every destination's built-in back button return
/// directly to the same Home instance, with the Home tab selected.
class _SectionRoute extends StatefulWidget {
  const _SectionRoute({
    required this.role,
    required this.first,
    required this.builder,
  });
  final TravelRole role;
  final HomeTab first;
  final SectionBuilder builder;

  @override
  State<_SectionRoute> createState() => _SectionRouteState();
}

class _SectionRouteState extends State<_SectionRoute> {
  late HomeTab _tab = widget.first;
  late Widget _content = widget.builder(widget.role, _tab);

  void _select(HomeTab next) {
    if (next == HomeTab.home) {
      Navigator.maybePop(context);
    } else if (next != _tab) {
      setState(() {
        _tab = next;
        _content = widget.builder(widget.role, next);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    resizeToAvoidBottomInset: false,
    body: KeyedSubtree(key: ValueKey(_tab), child: _content),
    bottomNavigationBar: BottomNavBar(
      role: widget.role,
      selected: _tab,
      onSelected: _select,
    ),
  );
}

class _HomeLink extends StatelessWidget {
  const _HomeLink({
    required this.icon,
    required this.label,
    required this.detail,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: colors.primaryContainer,
                foregroundColor: colors.onPrimaryContainer,
                child: Icon(icon),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: Theme.of(context).textTheme.titleMedium),
                    Text(
                      detail,
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}
