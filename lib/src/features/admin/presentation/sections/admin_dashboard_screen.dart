import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/ui/ds.dart';
import '../../../orders/domain/order.dart';
import '../../../stations/domain/station.dart';
import '../../application/admin_providers.dart';
import '../admin_nav.dart';
import '../widgets/admin_ui.dart';
import 'admin_orders_screen.dart';
import 'admin_stations_screen.dart';

/// لوحة القيادة: ملخّص اليوم، ما يحتاج إجراءً، المؤشّرات، وأحدث النشاط.
class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(adminStatsProvider);
    final attention = ref.watch(adminAttentionProvider);
    final users = ref.watch(adminCollectionProvider('users')).value ?? const [];
    final customers =
        users.where((u) => u.str('accountType') != 'station_owner').length;
    final owners = users.length - customers;
    final orders = ref.watch(adminRecentOrdersProvider).value ?? const <Order>[];
    final stations =
        ref.watch(adminStationsProvider).value ?? const <Station>[];
    final loading = ref.watch(adminRecentOrdersProvider).isLoading;

    return AdminPage(
      title: 'لوحة القيادة',
      onRefresh: () async {
        ref.invalidate(adminRecentOrdersProvider);
        ref.invalidate(adminStationsProvider);
      },
      children: [
        _TodayCard(stats: stats, loading: loading),
        const SizedBox(height: 14),
        if (attention.total > 0) ...[
          const SectionHeader(
              title: 'يحتاج انتباهك', padding: EdgeInsets.only(bottom: 10)),
          _AttentionList(attention: attention),
        ],
        const SectionHeader(title: 'نظرة عامة'),
        AdminKpiGrid(children: [
          AdminKpi(
            icon: Icons.water_drop_rounded,
            value: '${stats.totalStations}',
            label: 'إجمالي المحطات',
            onTap: () => openAdminSection(context, ref, AdminSection.stations),
          ),
          AdminKpi(
            icon: Icons.verified_rounded,
            value: '${stats.verifiedStations}',
            label: 'محطات موثّقة',
            color: AppColors.success,
          ),
          AdminKpi(
            icon: Icons.groups_rounded,
            value: '$customers',
            label: 'العملاء',
            color: const Color(0xFF7B57E0),
            onTap: () => openAdminSection(context, ref, AdminSection.users),
          ),
          AdminKpi(
            icon: Icons.storefront_rounded,
            value: '$owners',
            label: 'أصحاب المحطات',
            color: AppColors.navy,
          ),
          AdminKpi(
            icon: Icons.payments_rounded,
            value: adminMoney(stats.tradingVolume),
            label: 'حجم التداول',
            color: AppColors.success,
          ),
          AdminKpi(
            icon: Icons.account_balance_rounded,
            value: adminMoney(stats.commissions),
            label: 'عمولات المنصّة',
            color: AppColors.navy,
            onTap: () => openAdminSection(context, ref, AdminSection.finance),
          ),
          AdminKpi(
            icon: Icons.hourglass_top_rounded,
            value: '${stats.pendingStations}',
            label: 'قيد المراجعة',
            color: AppColors.warning,
            onTap: () => openAdminSection(context, ref, AdminSection.kyc),
          ),
          AdminKpi(
            icon: Icons.block_rounded,
            value: '${stats.blockedStations}',
            label: 'محطات محظورة',
            color: AppColors.danger,
          ),
        ]),
        const SectionHeader(title: 'توزيع حالات الطلبات'),
        AppCard(
          child: Column(
            children: [
              AdminBar(
                label: 'تم التوصيل',
                value: '${stats.completed} (${(stats.completedPct * 100).round()}%)',
                fraction: stats.completedPct,
                color: AppColors.success,
              ),
              AdminBar(
                label: 'قيد التنفيذ',
                value:
                    '${stats.inProgress} (${(stats.inProgressPct * 100).round()}%)',
                fraction: stats.inProgressPct,
                color: AppColors.warning,
              ),
              AdminBar(
                label: 'ملغاة',
                value:
                    '${stats.cancelled} (${(stats.cancelledPct * 100).round()}%)',
                fraction: stats.cancelledPct,
                color: AppColors.danger,
              ),
              Text(
                'من آخر ${stats.totalOrders} طلب على المنصّة',
                style: const TextStyle(
                    fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        SectionHeader(
          title: 'أحدث الطلبات',
          actionLabel: 'الكل',
          onAction: () => openAdminSection(context, ref, AdminSection.orders),
        ),
        if (orders.isEmpty)
          const AdminEmptyLine('لا طلبات بعد')
        else
          for (final o in orders.take(5)) AdminOrderTile(order: o),
        SectionHeader(
          title: 'أعلى المحطات تقييماً',
          actionLabel: 'الكل',
          onAction: () => openAdminSection(context, ref, AdminSection.stations),
        ),
        for (final s in ([...stations]
              ..sort((a, b) {
                final r = b.rating.compareTo(a.rating);
                return r != 0 ? r : b.ratingCount.compareTo(a.ratingCount);
              }))
            .take(5))
          AdminStationTile(station: s),
      ],
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.stats, required this.loading});
  final AdminStats stats;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final hour = DateTime.now().hour;
    final greeting = hour < 12 ? 'صباح الخير' : 'مساء الخير';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.navy, AppColors.primaryDark],
        ),
        borderRadius: AppRadius.card,
        boxShadow: AppShadows.primaryGlow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('$greeting 👋',
                  style: const TextStyle(color: Colors.white70, fontSize: 13)),
              const Spacer(),
              if (loading)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white70),
                ),
            ],
          ),
          const SizedBox(height: 4),
          const Text('ملخّص اليوم على غيث',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _TodayStat(
                    value: '${stats.ordersToday}', label: 'طلبات اليوم'),
              ),
              Container(
                  width: 1,
                  height: 36,
                  color: Colors.white.withValues(alpha: 0.2)),
              const SizedBox(width: 14),
              Expanded(
                child: _TodayStat(
                    value: adminMoney(stats.revenueToday),
                    label: 'مبيعات مُسلّمة اليوم'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TodayStat extends StatelessWidget {
  const _TodayStat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w700)),
        ),
        Text(label,
            style: const TextStyle(color: Colors.white70, fontSize: 12)),
      ],
    );
  }
}

class _AttentionList extends ConsumerWidget {
  const _AttentionList({required this.attention});
  final AdminAttention attention;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = [
      (AdminSection.kyc, attention.pendingKyc, 'محطات بانتظار التوثيق',
          Icons.verified_user_rounded, AppColors.warning),
      (AdminSection.payments, attention.walletRequests,
          'طلبات إيداع/سحب بانتظار موافقتك', Icons.account_balance_wallet_rounded,
          AppColors.primary),
      (AdminSection.support, attention.openTickets, 'رسائل دعم بانتظار ردّك',
          Icons.support_agent_rounded, const Color(0xFF7B57E0)),
      (AdminSection.reports, attention.openReports, 'بلاغات محتوى جديدة',
          Icons.flag_rounded, AppColors.danger),
    ];
    return Column(
      children: [
        for (final (section, count, label, icon, color) in items)
          if (count > 0)
            AdminListTile(
              leading: IconSquare(icon, color: color),
              title: '$count $label',
              subtitle: 'اضغط للمراجعة',
              trailing: const Icon(Icons.chevron_left_rounded,
                  color: AppColors.textTertiary),
              onTap: () => openAdminSection(context, ref, section),
            ),
      ],
    );
  }
}

/// سطر طلب موحّد (يُستخدم في القيادة والطلبات وتفاصيل المستخدم/المحطة).
class AdminOrderTile extends StatelessWidget {
  const AdminOrderTile({super.key, required this.order, this.showStation = true});
  final Order order;
  final bool showStation;

  @override
  Widget build(BuildContext context) {
    final tone = switch (order.status) {
      OrderStatus.delivered => BadgeTone.success,
      OrderStatus.cancelled => BadgeTone.danger,
      OrderStatus.pending => BadgeTone.warning,
      _ => BadgeTone.water,
    };
    return AdminListTile(
      leading: const IconSquare(Icons.receipt_long_rounded),
      title: [
        order.displayNumber,
        if (showStation) order.stationName,
      ].join(' · '),
      subtitle:
          '${order.customerName.isEmpty ? 'عميل' : order.customerName} · ${adminAgo(order.createdAt)} · ${adminMoney(order.total, digits: 2)}',
      trailing: StatusBadge(label: order.status.label, tone: tone),
      onTap: () => pushAdmin(context, AdminOrderDetailScreen(orderId: order.id)),
    );
  }
}

/// سطر محطة موحّد.
class AdminStationTile extends StatelessWidget {
  const AdminStationTile({super.key, required this.station, this.trailing});
  final Station station;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return AdminListTile(
      leading: WaterThumb(imageUrl: station.logoUrl, size: 44, radius: 12),
      title: station.name.isEmpty ? 'محطة بلا اسم' : station.name,
      subtitle: [
        station.shortAddress,
        '⭐ ${station.rating.toStringAsFixed(1)} (${station.ratingCount})',
      ].where((e) => e.isNotEmpty).join(' · '),
      trailing: trailing ?? stationStateBadge(station),
      onTap: () =>
          pushAdmin(context, AdminStationDetailScreen(stationId: station.id)),
    );
  }
}

StatusBadge stationStateBadge(Station s) {
  if (s.blocked) {
    return const StatusBadge(label: 'محظورة', tone: BadgeTone.danger);
  }
  if (s.isVerified) {
    return const StatusBadge(label: 'موثّقة', tone: BadgeTone.success);
  }
  return const StatusBadge(label: 'قيد المراجعة', tone: BadgeTone.warning);
}
