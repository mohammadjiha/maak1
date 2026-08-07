import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../alerts/presentation/order_alerts_listener.dart';
import '../../auth/application/auth_providers.dart';
import '../../addresses/presentation/address_list_screen.dart';
import '../../orders/presentation/my_orders_screen.dart';
import '../../orders/presentation/messages_screen.dart';
import '../../stations/presentation/favorites_screen.dart';
import '../../profile/presentation/profile_screen.dart';
import 'customer_home_screen.dart';

class CustomerTabIndexNotifier extends Notifier<int> {
  @override
  int build() => 0;
}

final customerTabIndexProvider =
    NotifierProvider<CustomerTabIndexNotifier, int>(CustomerTabIndexNotifier.new);

/// الهيكل السفلي لتطبيق العميل: خمسة تبويبات، المبني منها "الرئيسية".
class CustomerShell extends ConsumerStatefulWidget {
  const CustomerShell({super.key});

  @override
  ConsumerState<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends ConsumerState<CustomerShell> {

  static const _tabs = [
    (icon: Icons.home_outlined, active: Icons.home, label: 'الرئيسية'),
    (icon: Icons.receipt_long_outlined, active: Icons.receipt_long, label: 'طلباتي'),
    (icon: Icons.favorite_border, active: Icons.favorite, label: 'المفضلة'),
    (icon: Icons.mail_outline, active: Icons.mail, label: 'الرسائل'),
    (icon: Icons.person_outline, active: Icons.person, label: 'حسابي'),
  ];

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(customerTabIndexProvider);

    return Scaffold(
      // يستمع لطلبات العميل لحظياً فينبّهه عند تغيّر حالة أي طلب.
      body: CustomerAlertsListener(
        child: IndexedStack(
          index: index,
          children: const [
            CustomerHomeScreen(),
            MyOrdersScreen(),
            FavoritesScreen(),
            MessagesScreen(),
            ProfileScreen(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (value) =>
            ref.read(customerTabIndexProvider.notifier).state = value,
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


