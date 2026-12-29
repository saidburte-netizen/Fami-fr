import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Adaptive shell: bottom NavigationBar on phones, NavigationRail on wide screens.
class RootShell extends StatelessWidget {
  const RootShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _destinations = [
    (
      icon: Icons.dashboard_outlined,
      selected: Icons.dashboard_rounded,
      label: 'Home'
    ),
    (
      icon: Icons.devices_other_outlined,
      selected: Icons.devices_other_rounded,
      label: 'Devices'
    ),
    (icon: Icons.build_outlined, selected: Icons.build_rounded, label: 'Jobs'),
    (
      icon: Icons.menu_book_outlined,
      selected: Icons.menu_book_rounded,
      label: 'Library'
    ),
    (
      icon: Icons.grid_view_outlined,
      selected: Icons.grid_view_rounded,
      label: 'More'
    ),
  ];

  void _go(int index) {
    navigationShell.goBranch(index,
        initialLocation: index == navigationShell.currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: _go,
              labelType: NavigationRailLabelType.all,
              leading: const Padding(
                  padding: EdgeInsets.only(top: 8, bottom: 12),
                  child: _RailLogo()),
              destinations: [
                for (final d in _destinations)
                  NavigationRailDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selected),
                    label: Text(d.label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: navigationShell),
          ],
        ),
      );
    }
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: _go,
        destinations: [
          for (final d in _destinations)
            NavigationDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.selected),
              label: d.label,
            ),
        ],
      ),
    );
  }
}

class _RailLogo extends StatelessWidget {
  const _RailLogo();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        gradient: const LinearGradient(
            colors: [Color(0xFF22D3EE), Color(0xFF0E7490)]),
      ),
      child: Icon(Icons.bolt_rounded, color: scheme.onPrimary, size: 24),
    );
  }
}
