import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../auth/application/auth_providers.dart';
import '../../addresses/presentation/address_list_screen.dart';
import 'customer_home_screen.dart';

/// الهيكل السفلي لتطبيق العميل: خمسة تبويبات، المبني منها "الرئيسية".
class CustomerShell extends ConsumerStatefulWidget {
  const CustomerShell({super.key});

  @override
  ConsumerState<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends ConsumerState<CustomerShell> {
  int _index = 0;

  static const _tabs = [
    (icon: Icons.home_outlined, active: Icons.home, label: 'الرئيسية'),
    (icon: Icons.receipt_long_outlined, active: Icons.receipt_long, label: 'طلباتي'),
    (icon: Icons.favorite_border, active: Icons.favorite, label: 'المفضلة'),
    (icon: Icons.mail_outline, active: Icons.mail, label: 'الرسائل'),
    (icon: Icons.person_outline, active: Icons.person, label: 'حسابي'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          const CustomerHomeScreen(),
          const _ComingSoon(title: 'طلباتي'),
          const _ComingSoon(title: 'المفضلة'),
          const _ComingSoon(title: 'الرسائل'),
          _AccountTab(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.primary.withValues(alpha: 0.12),
        destinations: [
          for (final tab in _tabs)
            NavigationDestination(
              icon: Icon(tab.icon),
              selectedIcon: Icon(tab.active, color: AppColors.primary),
              label: tab.label,
            ),
        ],
      ),
    );
  }
}

class _ComingSoon extends StatelessWidget {
  const _ComingSoon({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: const Center(child: Text('قيد الإنشاء')),
    );
  }
}

class _AccountTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('حسابي')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.location_on_outlined),
            title: const Text('عناويني'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AddressListScreen()),
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('تسجيل الخروج'),
            onTap: () => ref.read(authRepositoryProvider).signOut(),
          ),
        ],
      ),
    );
  }
}
