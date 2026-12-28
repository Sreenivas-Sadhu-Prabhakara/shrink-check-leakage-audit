import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/repository.dart';
import 'data/store.dart';
import 'ui/check_screen.dart';
import 'ui/common.dart';
import 'ui/items_screen.dart';
import 'ui/other_screens.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Repository repo;
  try {
    repo = Repository(await SharedPreferences.getInstance());
  } on Exception {
    repo = Repository.unavailable();
  }
  runApp(ShrinkCheckApp(store: Store(repo)));
}

class ShrinkCheckApp extends StatelessWidget {
  const ShrinkCheckApp({required this.store, super.key});
  final Store store;

  @override
  Widget build(BuildContext context) => StoreScope(
    notifier: store,
    child: MaterialApp(
      title: 'Shrink Check',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const Home(),
    ),
  );
}

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int _tab = 0;
  static const _titles = ['Check', 'Items', 'History', 'About'];

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    if (store.damagedRaw != null) return const DamagedScreen();
    return Scaffold(
      appBar: AppBar(title: Text(_tab == 0 ? 'Shrink Check' : _titles[_tab])),
      body: SafeArea(
        child: switch (_tab) {
          0 => const CheckScreen(),
          1 => const ItemsScreen(),
          2 => const HistoryScreen(),
          _ => const AboutScreen(),
        },
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.fact_check_outlined), label: 'Check'),
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), label: 'Items'),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
          NavigationDestination(icon: Icon(Icons.info_outline), label: 'About'),
        ],
      ),
    );
  }
}
