import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/admin_providers.dart';
import 'admin_sections.dart';

/// أقسام لوحة المشرف. نفس القائمة تُعرض كقائمة جانبية على الشاشات العريضة،
/// وكأربعة تبويبات + «المزيد» على الجوال.
enum AdminSection {
  dashboard('لوحة القيادة', Icons.space_dashboard_rounded),
  orders('الطلبات', Icons.receipt_long_rounded),
  stations('المحطات', Icons.storefront_rounded),
  users('المستخدمون', Icons.groups_rounded),
  kyc('طلبات التوثيق', Icons.verified_user_rounded),
  payments('المدفوعات والمحافظ', Icons.account_balance_wallet_rounded),
  finance('العمولات والديون', Icons.calculate_rounded),
  plans('الباقات والاشتراكات', Icons.workspace_premium_rounded),
  support('تذاكر الدعم', Icons.support_agent_rounded),
  chats('المحادثات', Icons.forum_rounded),
  reviews('التقييمات', Icons.star_rounded),
  reports('البلاغات', Icons.flag_rounded),
  announcements('الإعلانات', Icons.campaign_rounded),
  coverage('مناطق التغطية', Icons.map_rounded),
  analytics('التقارير والتحليلات', Icons.insights_rounded),
  settings('إعدادات المنصّة', Icons.settings_rounded);

  const AdminSection(this.label, this.icon);
  final String label;
  final IconData icon;

  /// عدد العناصر التي تنتظر إجراءً في هذا القسم (لشارة القائمة).
  int badge(AdminAttention a) => switch (this) {
        AdminSection.kyc => a.pendingKyc,
        AdminSection.payments => a.walletRequests,
        AdminSection.support => a.openTickets,
        AdminSection.reports => a.openReports,
        _ => 0,
      };
}

/// التبويبات الثابتة على الجوال (الخامس «المزيد»).
const adminMobileTabs = [
  AdminSection.dashboard,
  AdminSection.orders,
  AdminSection.stations,
  AdminSection.users,
];

/// القسم الظاهر في التخطيط العريض.
class AdminSectionNotifier extends Notifier<AdminSection> {
  @override
  AdminSection build() => AdminSection.dashboard;
  void select(AdminSection s) => state = s;
}

final adminSectionProvider =
    NotifierProvider<AdminSectionNotifier, AdminSection>(
        AdminSectionNotifier.new);

/// التبويب الظاهر على الجوال (0..4).
class AdminTabNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void select(int i) => state = i;
}

final adminTabProvider =
    NotifierProvider<AdminTabNotifier, int>(AdminTabNotifier.new);

bool isWideAdmin(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= 900;

/// يفتح قسماً من أي مكان (لوحة القيادة، «المزيد»...) بالطريقة المناسبة
/// للشاشة: تبويب/قائمة جانبية أو صفحة جديدة.
void openAdminSection(BuildContext context, WidgetRef ref, AdminSection s) {
  if (isWideAdmin(context)) {
    ref.read(adminSectionProvider.notifier).select(s);
    Navigator.of(context).popUntil((r) => r.isFirst);
    return;
  }
  final tab = adminMobileTabs.indexOf(s);
  if (tab >= 0) {
    ref.read(adminTabProvider.notifier).select(tab);
    Navigator.of(context).popUntil((r) => r.isFirst);
  } else {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => adminSectionScreen(s)),
    );
  }
}

/// يفتح صفحة تفاصيل.
void pushAdmin(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
