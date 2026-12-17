import 'package:flutter/material.dart';

import '../screens/profile_page.dart';

class TopNavBar extends StatelessWidget implements PreferredSizeWidget {
  const TopNavBar({super.key});

  @override
  Widget build(BuildContext context) => AppBar(
    centerTitle: false,
    automaticallyImplyLeading: false,
    leading: Icon(
      Icons.explore_rounded,
      size: 30,
      color: Theme.of(context).colorScheme.primary,
    ),
    titleSpacing: 0,
    title: const Text(
      'Smart Tourism',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
    actions: [
      IconButton(
        tooltip: 'My profile',
        onPressed: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const ProfilePage())),
        icon: const Icon(Icons.person_outline_rounded),
      ),
      const SizedBox(width: 6),
    ],
  );

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}
