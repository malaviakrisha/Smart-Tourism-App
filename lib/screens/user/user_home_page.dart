import 'package:flutter/material.dart';

import '../../widgets/bottom_nav.dart';
import '../../widgets/role_home.dart';

class UserHomePage extends StatelessWidget {
  const UserHomePage({super.key});

  @override
  Widget build(BuildContext context) =>
      const RoleHome(role: TravelRole.tourist);
}
