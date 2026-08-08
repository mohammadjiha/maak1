import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../auth/application/auth_providers.dart';
import '../../orders/domain/order.dart';
import '../../stations/domain/station.dart';
import '../application/admin_providers.dart';

String _money(num v) {
  final s = v.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// لوحة تحكم المشرف العام — إشراف كامل على المنصّة (Firebase).
class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(adminStatsProvider);
    final usersCount = ref.watch(adminUsersCountProvider).value ?? 0;
    final pending = ref.watch(pendingStationsProvider);
    final top = ref.watch(topStationsProvider);
    final recent = ref.watch(adminRecentOrdersProvider).value ?? const <Order>[];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        title: const Text('لوحة التحكم الإدارية',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'تسجيل الخروج',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authRepositoryProvider).signOut(),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _kpiGrid(stats, usersCount),
          const SizedBox(height: 16),
          _StatusCard(stats: stats),
          const SizedBox(height: 16),
          _PendingStationsCard(pending: pending),
          const SizedBox(height: 16),
          _TopStationsCard(stations: top),
          const SizedBox(height: 16),
          _RecentOrdersCard(orders: recent),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _kpiGrid(AdminStats s, int users) {
    final items = [
      (label: 'إجمالي المحطات', value: '${s.totalStations}', icon: Icons.storefront, color: AppColors.primary),
      (label: 'المحطات النشطة', value: '${s.activeStations}', icon: Icons.check_circle, color: Colors.green),
      (label: 'قيد الانتظار', value: '${s.pendingStations}', icon: Icons.hourglass_bottom, color: Colors.orange),
      (label: 'طلبات اليوم', value: '${s.ordersToday}', icon: Icons.receipt_long, color: AppColors.primaryDark),
      (label: 'حجم التداول', value: '${_money(s.tradingVolume)} د.أ', icon: Icons.trending_up, color: Colors.teal),
      (label: 'العمولات', value: '${_money(s.commissions)} د.أ', icon: Icons.percent, color: Colors.indigo),
      (label: 'المستخدمون', value: '$users', icon: Icons.groups, color: Colors.blueGrey),
      (label: 'إجمالي الطلبات', value: '${s.totalOrders}', icon: Icons.list_alt, color: Colors.brown),
    ];
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 2.4,
      children: [for (final i in items) _KpiCard(i.label, i.value, i.icon, i.color)],
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard(this.label, this.value, this.icon, this.color);
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(value,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: AppColors.navy)),
                ),
                Text(label,
                    style: const TextStyle(color: Colors.grey, fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

BoxDecoration _card() => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.grey.shade200),
    );

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.icon});
  final String title;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(title,
            style: const TextStyle(
                color: AppColors.navy,
                fontSize: 14,
                fontWeight: FontWeight.bold)),
        if (icon != null) ...[
          const SizedBox(width: 8),
          Icon(icon, color: AppColors.primary, size: 18),
        ],
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.stats});
  final AdminStats stats;

  @override
  Widget build(BuildContext context) {
    Widget row(String label, double pct, Color c) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Text('${(pct * 100).round()}%',
                  style: const TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.bold,
                      fontSize: 12)),
              const SizedBox(width: 10),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: pct,
                    minHeight: 7,
                    backgroundColor: AppColors.background,
                    valueColor: AlwaysStoppedAnimation(c),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(label,
                  style: const TextStyle(color: Colors.grey, fontSize: 12)),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionTitle('توزيع حالات الطلب', icon: Icons.pie_chart_outline),
          const SizedBox(height: 12),
          row('مكتمل', stats.completedPct, Colors.green),
          row('قيد التنفيذ', stats.inProgressPct, AppColors.primary),
          row('ملغى', stats.cancelledPct, Colors.red),
        ],
      ),
    );
  }
}

class _PendingStationsCard extends ConsumerWidget {
  const _PendingStationsCard({required this.pending});
  final List<Station> pending;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionTitle('طلبات انضمام المحطات (${pending.length})',
              icon: Icons.add_business),
          const SizedBox(height: 12),
          if (pending.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('لا توجد طلبات انضمام معلّقة',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey, fontSize: 12)),
            )
          else
            for (final s in pending) ...[
              _PendingRow(station: s),
              const Divider(height: 16),
            ],
        ],
      ),
    );
  }
}

class _PendingRow extends ConsumerWidget {
  const _PendingRow({required this.station});
  final Station station;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(approveStationProvider).isLoading;
    return Row(
      children: [
        ElevatedButton(
          onPressed: busy
              ? null
              : () async {
                  final ok = await ref
                      .read(approveStationProvider.notifier)
                      .approve(station.id);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content:
                            Text(ok ? 'تم اعتماد المحطة' : 'تعذّر الاعتماد')),
                  );
                },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.navy,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 16),
          ),
          child: const Text('قبول', style: TextStyle(color: Colors.white)),
        ),
        const Spacer(),
        Expanded(
          flex: 4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('محطة ${station.name}',
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: AppColors.navy)),
              Text(
                  [station.region, station.city]
                      .where((e) => e.isNotEmpty)
                      .join(' — '),
                  textAlign: TextAlign.end,
                  style: const TextStyle(color: Colors.grey, fontSize: 11)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        const CircleAvatar(
          radius: 18,
          backgroundColor: AppColors.background,
          child: Icon(Icons.water_drop, color: AppColors.primary, size: 18),
        ),
      ],
    );
  }
}

class _TopStationsCard extends StatelessWidget {
  const _TopStationsCard({required this.stations});
  final List<Station> stations;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionTitle('أعلى المحطات أداءً', icon: Icons.emoji_events),
          const SizedBox(height: 12),
          if (stations.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('لا توجد محطات بعد',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey, fontSize: 12)),
            )
          else
            for (final s in stations) ...[
              Row(
                children: [
                  Row(
                    children: [
                      const Icon(Icons.star, color: Colors.amber, size: 14),
                      const SizedBox(width: 2),
                      Text(s.rating.toStringAsFixed(1),
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 12)),
                    ],
                  ),
                  const Spacer(),
                  Expanded(
                    flex: 4,
                    child: Text('محطة ${s.name}',
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            color: AppColors.navy)),
                  ),
                ],
              ),
              const Divider(height: 16),
            ],
        ],
      ),
    );
  }
}

class _RecentOrdersCard extends StatelessWidget {
  const _RecentOrdersCard({required this.orders});
  final List<Order> orders;

  @override
  Widget build(BuildContext context) {
    final list = orders.take(8).toList();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionTitle('آخر الطلبات', icon: Icons.history),
          const SizedBox(height: 12),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('لا توجد طلبات بعد',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey, fontSize: 12)),
            )
          else
            for (final o in list) ...[
              Row(
                children: [
                  Text('${o.total.toStringAsFixed(2)} د.أ',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: AppColors.primaryDark)),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(6)),
                    child: Text(o.status.label,
                        style: const TextStyle(
                            fontSize: 10, color: Colors.grey)),
                  ),
                  const Spacer(),
                  Expanded(
                    flex: 4,
                    child: Text('محطة ${o.stationName} • ${o.displayNumber}',
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.navy)),
                  ),
                ],
              ),
              const Divider(height: 14),
            ],
        ],
      ),
    );
  }
}
