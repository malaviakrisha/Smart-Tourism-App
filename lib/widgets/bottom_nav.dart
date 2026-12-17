import 'package:flutter/material.dart';

enum TravelRole { tourist, artist, admin }

enum HomeTab {
  home('Home', Icons.home_outlined, Icons.home_rounded),
  trips('Trips', Icons.route_outlined, Icons.route_rounded),
  shops('Shops', Icons.storefront_outlined, Icons.storefront_rounded),
  bookings('Bookings', Icons.event_note_outlined, Icons.event_note_rounded),
  dashboard('Overview', Icons.bar_chart_outlined, Icons.bar_chart_rounded),
  feedback('Feedback', Icons.rate_review_outlined, Icons.rate_review_rounded);

  const HomeTab(this.label, this.icon, this.activeIcon);
  final String label;
  final IconData icon;
  final IconData activeIcon;
}

/// Selection belongs to the page showing the content. The bar never pushes routes.
class BottomNavBar extends StatelessWidget {
  const BottomNavBar({
    super.key,
    required this.role,
    required this.selected,
    required this.onSelected,
  });

  final TravelRole role;
  final HomeTab selected;
  final ValueChanged<HomeTab> onSelected;

  static List<HomeTab> tabsFor(TravelRole role) => switch (role) {
    TravelRole.tourist => const [
      HomeTab.home,
      HomeTab.trips,
      HomeTab.shops,
      HomeTab.bookings,
    ],
    TravelRole.artist => const [
      HomeTab.home,
      HomeTab.shops,
      HomeTab.bookings,
      HomeTab.feedback,
    ],
    TravelRole.admin => const [
      HomeTab.home,
      HomeTab.dashboard,
      HomeTab.shops,
      HomeTab.bookings,
    ],
  };

  @override
  Widget build(BuildContext context) {
    final tabs = tabsFor(role);
    final narrow =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(12) > 15;
    return NavigationBar(
      selectedIndex: tabs.indexOf(selected),
      height: 72,
      labelBehavior: narrow
          ? NavigationDestinationLabelBehavior.onlyShowSelected
          : NavigationDestinationLabelBehavior.alwaysShow,
      onDestinationSelected: (index) {
        if (tabs[index] != selected) onSelected(tabs[index]);
      },
      destinations: [
        for (final tab in tabs)
          NavigationDestination(
            key: ValueKey('tab-${tab.name}'),
            icon: Icon(tab.icon),
            selectedIcon: Icon(tab.activeIcon),
            tooltip: tab.label,
            label: tab.label,
          ),
      ],
    );
  }
}
