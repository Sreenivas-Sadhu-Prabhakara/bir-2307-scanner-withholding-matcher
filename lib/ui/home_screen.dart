import 'package:flutter/material.dart';

import '../data/app_store.dart';
import 'books_tab.dart';
import 'certificates_tab.dart';
import 'match_tab.dart';
import 'sawt_tab.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({required this.store, super.key});

  final AppStore store;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final s = store.settings;
        return Scaffold(
          appBar: AppBar(
            title: const Text('2307 to SAWT'),
            actions: [
              TextButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SettingsScreen(store: store),
                  ),
                ),
                icon: const Icon(Icons.tune),
                label: const Text('Settings'),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(28),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Form ${s.form} · ${s.period.label}'
                    '${store.canPersist ? '' : ' · storage unavailable, work will not be kept'}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
            ),
          ),
          body: switch (_tab) {
            0 => CertificatesTab(store: store),
            1 => BooksTab(store: store),
            2 => MatchTab(store: store),
            _ => SawtTab(store: store),
          },
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.description_outlined),
                label: 'Certificates',
              ),
              NavigationDestination(
                icon: Icon(Icons.menu_book_outlined),
                label: 'Books',
              ),
              NavigationDestination(
                icon: Icon(Icons.compare_arrows),
                label: 'Match',
              ),
              NavigationDestination(
                icon: Icon(Icons.fact_check_outlined),
                label: 'SAWT',
              ),
            ],
          ),
        );
      },
    );
  }
}
