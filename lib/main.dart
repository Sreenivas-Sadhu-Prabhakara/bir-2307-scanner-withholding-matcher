import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/app_store.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // If the device will not give the app storage, it still opens and still
  // adds up — it just cannot keep the work, and the home screen says so.
  SharedPreferences? prefs;
  try {
    prefs = await SharedPreferences.getInstance();
  } on Exception {
    prefs = null;
  }
  runApp(SawtApp(store: AppStore(prefs)));
}

class SawtApp extends StatelessWidget {
  const SawtApp({required this.store, super.key});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '2307 to SAWT',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: HomeScreen(store: store),
    );
  }
}
