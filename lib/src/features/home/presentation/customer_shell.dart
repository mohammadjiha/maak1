import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../../core/persistence/local_store.dart';
import '../../../core/persistence/screen_journal.dart';
import '../../restoration/last_screen_restorer.dart';
import '../../../core/ui/ds.dart';
import '../../alerts/presentation/order_alerts_listener.dart';
import '../../alerts/presentation/support_alerts_listener.dart';
import '../../orders/presentation/my_orders_screen.dart';
import '../../orders/presentation/messages_screen.dart';
import '../../stations/presentation/favorites_screen.dart';
import '../../profile/presentation/profile_screen.dart';
import '../../support/application/ticket_providers.dart';
import 'customer_home_screen.dart';

class CustomerTabIndexNotifier extends Notifier<int> {
  @override
  int build() {
    // حساب آخر على نفس الجهاز يبدأ من التبويب الأول لا من تبويب من سبقه.
    // التبويب الأخير لنفس الحساب يُستعاد عند فتح التطبيق من جديد.
    final uid = ref.watch(authStateProvider.select((user) => user.value));
    if (uid == null) return 0;
    final saved = ref
        .read(localStoreProvider)
        .read(uid, StoreNamespace.tab, 'customer')
        ?.data['index'];
    return saved is int && saved >= 0 && saved < 5 ? saved : 0;
  }

  /// الانتقال إلى تبويب: 0 الرئيسية، 1 طلباتي، 2 المفضلة، 3 الرسائل، 4 حسابي.
  void select(int index) {
    state = index;
    final uid = ref.read(authStateProvider).value;
    if (uid != null) {
      ref.read(localStoreProvider).write(uid, StoreNamespace.tab, 'customer', {
        'index': index,
      });
    }
  }
}

final customerTabIndexProvider =
    NotifierProvider<CustomerTabIndexNotifier, int>(
      CustomerTabIndexNotifier.new,
    );

/// الهيكل السفلي لتطبيق العميل: خمسة تبويبات.
class CustomerShell extends ConsumerStatefulWidget {
  const CustomerShell({super.key});

  @override
  ConsumerState<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends ConsumerState<CustomerShell> {
  // في الشريط تظهر أيقونة التبويب وحدها (الاسم للمختار فقط)، فكل أيقونة
  // تدلّ مباشرة على محتوى شاشتها.
  static const _tabs = [
    // الرئيسية: المحطات القريبة على الخريطة وفي القائمة.
    (
      icon: Icons.storefront_outlined,
      active: Icons.storefront_rounded,
      label: 'الرئيسية',
    ),
    // طلباتي: توصيلات جارية وسابقة.
    (
      icon: Icons.local_shipping_outlined,
      active: Icons.local_shipping_rounded,
      label: 'طلباتي',
    ),
    (
      icon: Icons.favorite_border_rounded,
      active: Icons.favorite_rounded,
      label: 'المفضلة',
    ),
    // الرسائل: عدة محادثات (محطات ومندوبون ودعم).
    (icon: Icons.forum_outlined, active: Icons.forum_rounded, label: 'الرسائل'),
    (
      icon: Icons.account_circle_outlined,
      active: Icons.account_circle_rounded,
      label: 'حسابي',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(customerTabIndexProvider);
    // رد جديد من الإدارة: شارة على تبويب الرسائل (محادثة الدعم مثبّتة فيه).
    final supportUnread =
        ref.watch(supportChatTicketProvider)?.customerUnread ?? false;

    return Scaffold(
      // المحتوى يمرّ خلف الشريط العائم فيبقى ما حوله شفافاً.
      extendBody: true,
      // يستمع لطلبات العميل لحظياً فينبّهه عند تغيّر حالة أي طلب.
      body: LastScreenRestorer(
        role: JournalRole.customer,
        child: CustomerAlertsListener(
          child: SupportAlertsListener(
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
        ),
      ),
      bottomNavigationBar: FloatingNavBar(
        selectedIndex: index,
        onSelected: (value) =>
            ref.read(customerTabIndexProvider.notifier).select(value),
        items: [
          for (final (i, tab) in _tabs.indexed)
            FloatingNavItem(
              icon: tab.icon,
              activeIcon: tab.active,
              label: tab.label,
              badge: i == 3 && supportUnread ? 1 : 0,
            ),
        ],
      ),
    );
  }
}
