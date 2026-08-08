import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../auth/application/auth_providers.dart';
import 'admin_dashboard_screen.dart';
import 'admin_stations_screen.dart';

/// تخطيط لوحة المشرف على الويب: قائمة جانبية + منطقة محتوى (سطح مكتب).
class AdminWebLayout extends ConsumerStatefulWidget {
  const AdminWebLayout({super.key});

  @override
  ConsumerState<AdminWebLayout> createState() => _AdminWebLayoutState();
}

class _AdminWebLayoutState extends ConsumerState<AdminWebLayout> {
  int _section = 0;

  static const _items = [
    (icon: Icons.dashboard_outlined, label: 'لوحة القيادة'),
    (icon: Icons.water_drop_outlined, label: 'المحطات'),
    (icon: Icons.groups_outlined, label: 'العملاء'),
    (icon: Icons.receipt_long_outlined, label: 'الطلبات'),
    (icon: Icons.insights_outlined, label: 'التقارير'),
    (icon: Icons.settings_outlined, label: 'الإعدادات'),
  ];

  @override
  Widget build(BuildContext context) {
    final content = <Widget>[
      const AdminDashboardScreen(),
      const AdminStationsScreen(),
      const _Soon('العملاء'),
      const _Soon('الطلبات'),
      const _Soon('التقارير'),
      const _Soon('الإعدادات'),
    ];

    // على الشاشات الصغيرة نكتفي بالمحتوى (يبقى شغّالاً على أي حجم).
    final wide = MediaQuery.of(context).size.width >= 800;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Row(
        children: [
          if (wide) _sidebar(),
          Expanded(child: content[_section]),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _section,
              onDestinationSelected: (v) => setState(() => _section = v),
              destinations: [
                for (final i in _items)
                  NavigationDestination(icon: Icon(i.icon), label: i.label),
              ],
            ),
    );
  }

  Widget _sidebar() {
    return Container(
      width: 250,
      color: AppColors.navy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 28),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('ماءك',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold)),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    shape: BoxShape.circle),
                child: const Icon(Icons.water_drop,
                    color: Colors.white, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text('لوحة تحكم المسؤول',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white54, fontSize: 12)),
          const SizedBox(height: 24),
          for (var i = 0; i < _items.length; i++) _navItem(i),
          const Spacer(),
          const Divider(color: Colors.white24),
          _tile(
            icon: Icons.logout,
            label: 'تسجيل الخروج',
            selected: false,
            color: Colors.redAccent,
            onTap: () => ref.read(authRepositoryProvider).signOut(),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _navItem(int i) => _tile(
        icon: _items[i].icon,
        label: _items[i].label,
        selected: _section == i,
        onTap: () => setState(() => _section = i),
      );

  Widget _tile({
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
    Color? color,
  }) {
    final fg = color ?? (selected ? Colors.white : Colors.white70);
    return Material(
      color: selected ? Colors.white.withValues(alpha: 0.10) : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            border: Border(
              right: BorderSide(
                color: selected ? AppColors.primary : Colors.transparent,
                width: 3,
              ),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(label,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                        color: fg,
                        fontSize: 14,
                        fontWeight:
                            selected ? FontWeight.bold : FontWeight.normal)),
              ),
              const SizedBox(width: 10),
              Icon(icon, color: fg, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _Soon extends StatelessWidget {
  const _Soon(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(title,
            style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: AppColors.navy)),
        centerTitle: true,
      ),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.construction, size: 56, color: Colors.grey),
            const SizedBox(height: 12),
            Text('قسم $title قيد الإنشاء',
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}
