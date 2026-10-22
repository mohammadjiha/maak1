import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ds.dart';
import '../../alerts/presentation/order_alerts_listener.dart';
import '../../alerts/presentation/support_alerts_listener.dart';
import '../../orders/domain/order.dart';
import '../../orders/presentation/owner_orders_screen.dart';
import '../../reports/application/reports_providers.dart';
import '../../reports/presentation/reports_screen.dart';
import '../../stations/presentation/products_screen.dart';
import '../../wallet/presentation/wallet_screen.dart';
import '../../profile/presentation/profile_screen.dart';

class OwnerTabIndexNotifier extends Notifier<int> {
  // نبدأ بتبويب الطلبات: أهم ما يحتاجه صاحب المحطة لحظة فتح التطبيق.
  @override
  int build() => 1;

  void select(int index) => state = index;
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
    (icon: Icons.insights_outlined, active: Icons.insights_rounded, label: 'الرئيسية'),
    (icon: Icons.receipt_long_outlined, active: Icons.receipt_long_rounded, label: 'الطلبات'),
    (icon: Icons.water_drop_outlined, active: Icons.water_drop_rounded, label: 'المنتجات'),
    (icon: Icons.account_balance_wallet_outlined, active: Icons.account_balance_wallet_rounded, label: 'المحفظة'),
    (icon: Icons.person_outline_rounded, active: Icons.person_rounded, label: 'حسابي'),
  ];

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(ownerTabIndexProvider);
    // عدد الطلبات الجديدة بانتظار الرد — يظهر كشارة على تبويب الطلبات.
    // select: الهيكل كله يُعاد بناؤه فقط عند تغيّر العدد، لا مع كل تحديث طلب.
    final pending = ref.watch(stationOrdersProvider.select((a) =>
        (a.value ?? const <Order>[])
            .where((o) => o.status == OrderStatus.pending)
            .length));

    return Scaffold(
      // المحتوى يمرّ خلف الشريط العائم فيبقى ما حوله شفافاً.
      extendBody: true,
      // يستمع لطلبات المحطة لحظياً فيطلق التنبيهات والإشعارات مهما كان التبويب.
      body: OwnerAlertsListener(
        child: SupportAlertsListener(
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
      ),
      // نفس شريط التنقّل العائم في تطبيق العميل، مع شارة بعدد الطلبات الجديدة.
      bottomNavigationBar: FloatingNavBar(
        selectedIndex: index,
        onSelected: (value) =>
            ref.read(ownerTabIndexProvider.notifier).select(value),
        items: [
          for (var i = 0; i < _tabs.length; i++)
            FloatingNavItem(
              icon: _tabs[i].icon,
              activeIcon: _tabs[i].active,
              label: _tabs[i].label,
              // عدد الطلبات الجديدة على تبويب الطلبات.
              badge: i == 1 ? pending : 0,
            ),
        ],
      ),
    );
  }
}
