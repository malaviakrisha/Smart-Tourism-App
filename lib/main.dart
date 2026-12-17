import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'firebase_options.dart';
import 'utils/app_theme.dart';
import 'widget_tree.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Initialize Hive offline storage
  await Hive.initFlutter();
  final cache = await Hive.openBox('itineraries_cache');
  // Old versions persisted one backend token across unrelated users.
  if (cache.containsKey('backend_jwt')) await cache.delete('backend_jwt');

  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.home});

  final Widget? home;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Smart Tourism',
      theme: AppTheme.lightTheme,
      home: home ?? const WidgetTree(),
    );
  }
}
