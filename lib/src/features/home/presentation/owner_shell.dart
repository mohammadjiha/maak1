import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../alerts/presentation/order_alerts_listener.dart';
import '../../orders/presentation/owner_orders_screen.dart';
import '../../reports/presentation/reports_screen.dart';
import '../../stations/presentation/products_screen.dart';
import '../../wallet/presentation/wallet_screen.dart';
import '../../profile/presentation/profile_screen.dart';

class OwnerTabIndexNotifier extends Notifier<int> {
  @override
  int build() => 3; // نبدأ بتبويب المحفظة بناءً على الطلب (Index 3)
}

final ownerTabIndexProvider =
    NotifierProvider<OwnerTabIndexNotifier, int>(OwnerTabIndexNotifier.new);

class OwnerShell extends ConsumerStatefulWidget {
  const OwnerShell({super.key});

  @override
  ConsumerState<OwnerShell> createState() => _OwnerShellState();
}

class _OwnerShellState extends ConsumerState<OwnerShell> {

  static const _tabs = [
    // «الرئيسية» هي لوحة التقارير والتحليلات، فأيقونتها تعبّر عن ذلك.
    (icon: Icons.insights_outlined, active: Icons.insights, label: 'الرئيسية'),
    (icon: Icons.receipt_long_outlined, active: Icons.receipt_long, label: 'الطلبات'),
    (icon: Icons.water_drop_outlined, active: Icons.water_drop, label: 'المنتجات'),
    (icon: Icons.account_balance_wallet_outlined, active: Icons.account_balance_wallet, label: 'المحفظة'),
    (icon: Icons.person_outline, active: Icons.person, label: 'الملف'),
  ];

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(ownerTabIndexProvider);

    return Scaffold(
      // يستمع لطلبات المحطة لحظياً فيطلق التنبيهات والإشعارات مهما كان التبويب.
      body: OwnerAlertsListener(
        child: IndexedStack(
          index: index,
          children: const [
            ReportsScreen(),
            OwnerOrdersScreen(),
            ProductsScreen(),
            WalletScreen(),
            ProfileScreen(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (value) =>
            ref.read(ownerTabIndexProvider.notifier).state = value,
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
