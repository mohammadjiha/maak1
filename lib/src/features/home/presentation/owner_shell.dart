import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../../core/persistence/local_store.dart';
import '../../../core/persistence/screen_journal.dart';
import '../../restoration/last_screen_restorer.dart';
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
  int build() {
    // حساب آخر على نفس الجهاز يبدأ من التبويب الأول لا من تبويب من سبقه.
    // التبويب الأخير لنفس الحساب يُستعاد عند فتح التطبيق من جديد.
    final uid = ref.watch(authStateProvider.select((user) => user.value));
    if (uid == null) return 1;
    final saved = ref
        .read(localStoreProvider)
        .read(uid, StoreNamespace.tab, 'owner')
        ?.data['index'];
    return saved is int && saved >= 0 && saved < 5 ? saved : 1;
  }

  void select(int index) {
    state = index;
    final uid = ref.read(authStateProvider).value;
    if (uid != null) {
      ref.read(localStoreProvider).write(uid, StoreNamespace.tab, 'owner', {
        'index': index,
      });
    }
  }
}

final ownerTabIndexProvider = NotifierProvider<OwnerTabIndexNotifier, int>(
  OwnerTabIndexNotifier.new,
);

class OwnerShell extends ConsumerStatefulWidget {
  const OwnerShell({super.key});

  @override
  ConsumerState<OwnerShell> createState() => _OwnerShellState();
}

class _OwnerShellState extends ConsumerState<OwnerShell> {
  // في الشريط تظهر أيقونة التبويب وحدها (الاسم للمختار فقط)، فكل أيقونة
  // تدلّ مباشرة على محتوى شاشتها.
  static const _tabs = [
    // «الرئيسية» هي لوحة التقارير والتحليلات.
    (
      icon: Icons.analytics_outlined,
      active: Icons.analytics_rounded,
      label: 'الرئيسية',
    ),
    // الطلبات: صندوق الطلبات الواردة، وعليه شارة الجديد منها.
    (
      icon: Icons.move_to_inbox_outlined,
      active: Icons.move_to_inbox_rounded,
      label: 'الطلبات',
    ),
    // المنتجات: كتالوج المحطة ومخزونها.
    (
      icon: Icons.inventory_2_outlined,
      active: Icons.inventory_2_rounded,
      label: 'المنتجات',
    ),
    (
      icon: Icons.account_balance_wallet_outlined,
      active: Icons.account_balance_wallet_rounded,
      label: 'المحفظة',
    ),
    (
      icon: Icons.account_circle_outlined,
      active: Icons.account_circle_rounded,
      label: 'حسابي',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(ownerTabIndexProvider);
    // عدد الطلبات الجديدة بانتظار الرد — يظهر كشارة على تبويب الطلبات.
    // select: الهيكل كله يُعاد بناؤه فقط عند تغيّر العدد، لا مع كل تحديث طلب.
    final pending = ref.watch(
      stationOrdersProvider.select(
        (a) => (a.value ?? const <Order>[])
            .where((o) => o.status == OrderStatus.pending)
            .length,
      ),
    );

    return Scaffold(
      // المحتوى يمرّ خلف الشريط العائم فيبقى ما حوله شفافاً.
      extendBody: true,
      // يستمع لطلبات المحطة لحظياً فيطلق التنبيهات والإشعارات مهما كان التبويب.
      body: LastScreenRestorer(
        role: JournalRole.owner,
        child: OwnerAlertsListener(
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
