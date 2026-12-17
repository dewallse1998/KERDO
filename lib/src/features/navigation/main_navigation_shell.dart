import 'package:flutter/material.dart';
import '../bookings/bookings_screen.dart';
import '../catalog/catalog_screen.dart';
import '../home/home_screen.dart';
import '../messages/messages_screen.dart';
import '../profile/profile_screen.dart';

class MainNavigationShell extends StatefulWidget {
  const MainNavigationShell({super.key});
  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  int _index = 0;
  String _query = '';
  void _openCatalog([String query = '']) => setState(() {
        _query = query;
        _index = 1;
      });

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      HomeScreen(
          onBrowse: () => _openCatalog(), onCategorySelected: _openCatalog),
      CatalogScreen(initialQuery: _query),
      const BookingsScreen(),
      const MessagesScreen(),
      const ProfileScreen(),
    ];
    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Beranda'),
          NavigationDestination(
              icon: Icon(Icons.search_rounded), label: 'Jasa'),
          NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined), label: 'Pesanan'),
          NavigationDestination(
              icon: Icon(Icons.chat_bubble_outline_rounded), label: 'Pesan'),
          NavigationDestination(
              icon: Icon(Icons.person_outline_rounded), label: 'Profil'),
        ],
      ),
    );
  }
}
