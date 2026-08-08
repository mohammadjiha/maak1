import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import 'admin_dashboard_screen.dart';
import 'admin_stations_screen.dart';

/// هيكل لوحة المشرف مع تنقّل سفلي بين أقسامها.
class AdminShell extends ConsumerStatefulWidget {
  const AdminShell({super.key});

  @override
  ConsumerState<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends ConsumerState<AdminShell> {
  int _index = 0;

  static const _tabs = [
    (icon: Icons.dashboard_outlined, active: Icons.dashboard, label: 'القيادة'),
    (icon: Icons.water_drop_outlined, active: Icons.water_drop, label: 'المحطات'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [
          AdminDashboardScreen(),
          AdminStationsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (v) => setState(() => _index = v),
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.primary.withValues(alpha: 0.12),
        destinations: [
          for (final t in _tabs)
            NavigationDestination(
              icon: Icon(t.icon),
              selectedIcon: Icon(t.active, color: AppColors.primary),
              label: t.label,
            ),
        ],
      ),
    );
  }
}
