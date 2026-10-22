import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/ds.dart';
import '../../../orders/domain/order.dart';
import '../../../stations/domain/station.dart';
import '../../application/admin_providers.dart';
import '../widgets/admin_ui.dart';

/// تقارير المنصّة: المبيعات والطلبات اليومية، الحالات، وأعلى المحطات.
class AdminAnalyticsScreen extends ConsumerStatefulWidget {
  const AdminAnalyticsScreen({super.key});

  @override
  ConsumerState<AdminAnalyticsScreen> createState() =>
      _AdminAnalyticsScreenState();
}

class _AdminAnalyticsScreenState extends ConsumerState<AdminAnalyticsScreen> {
  int _days = 14;

  @override
  Widget build(BuildContext context) {
    final orders = ref.watch(adminRecentOrdersProvider).value ?? const <Order>[];
    final stations = ref.watch(adminStationsProvider).value ?? const <Station>[];
    final users = ref.watch(adminCollectionProvider('users')).value ?? const [];

    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    final sales = <double>[], counts = <double>[], signups = <double>[];
    final labels = <String>[];
    for (var i = _days - 1; i >= 0; i--) {
      final d = start.subtract(Duration(days: i));
      final next = d.add(const Duration(days: 1));
      bool inDay(DateTime? t) => t != null && !t.isBefore(d) && t.isBefore(next);
      final dayOrders = orders.where((o) => inDay(o.createdAt));
      counts.add(dayOrders.length.toDouble());
      sales.add(dayOrders
          .where((o) => o.status == OrderStatus.delivered)
          .fold<double>(0, (s, o) => s + o.total));
      signups.add(users
          .where((u) => inDay(u.date('createdAt', const ['joinedAt'])))
          .length
          .toDouble());
      labels.add(_days <= 14 ? '${d.day}/${d.month}' : (i % 5 == 0 ? '${d.day}/${d.month}' : ''));
    }
    final periodSales = sales.fold<double>(0, (a, b) => a + b);
    final periodOrders = counts.fold<double>(0, (a, b) => a + b).round();

    // توزيع كل الحالات.
    final byStatus = <OrderStatus, int>{};
    for (final o in orders) {
      byStatus[o.status] = (byStatus[o.status] ?? 0) + 1;
    }

    // أعلى المحطات مبيعاً.
    final top = [
      for (final s in stations)
        (
          s,
          orders
              .where((o) =>
                  o.stationId == s.id && o.status == OrderStatus.delivered)
              .fold<double>(0, (a, o) => a + o.total)
        ),
    ].where((e) => e.$2 > 0).toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    final topMax = top.isEmpty ? 1.0 : top.first.$2;

    // أكثر المدن طلباً (من عناوين الطلبات/المحطات).
    final byCity = <String, int>{};
    for (final o in orders) {
      final city = stations
              .where((s) => s.id == o.stationId)
              .firstOrNull
              ?.city ??
          '';
      if (city.isNotEmpty) byCity[city] = (byCity[city] ?? 0) + 1;
    }
    final cities = byCity.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final cityMax = cities.isEmpty ? 1 : cities.first.value;

    return AdminPage(
      title: 'التقارير والتحليلات',
      subtitle: 'من آخر ${orders.length} طلب',
      children: [
        SegmentedTabs(
          labels: const ['7 أيام', '14 يوماً', '30 يوماً'],
          index: switch (_days) { 7 => 0, 14 => 1, _ => 2 },
          onChanged: (i) => setState(() => _days = const [7, 14, 30][i]),
        ),
        const SizedBox(height: 12),
        AdminKpiGrid(children: [
          AdminKpi(
              icon: Icons.payments_rounded,
              value: adminMoney(periodSales),
              label: 'مبيعات مُسلّمة',
              color: AppColors.success),
          AdminKpi(
              icon: Icons.receipt_long_rounded,
              value: '$periodOrders',
              label: 'طلبات الفترة'),
          AdminKpi(
              icon: Icons.person_add_alt_1_rounded,
              value: '${signups.fold<double>(0, (a, b) => a + b).round()}',
              label: 'مستخدمون جدد',
              color: const Color(0xFF7B57E0)),
          AdminKpi(
              icon: Icons.shopping_basket_rounded,
              value: periodOrders == 0
                  ? '—'
                  : adminMoney(periodSales / periodOrders),
              label: 'متوسط قيمة الطلب',
              color: AppColors.navy),
        ]),
        const SectionHeader(title: 'المبيعات اليومية'),
        AppCard(
          child: AdminColumnsChart(
              values: sales, labels: labels, color: AppColors.success),
        ),
        const SectionHeader(title: 'الطلبات الجديدة يومياً'),
        AppCard(child: AdminColumnsChart(values: counts, labels: labels)),
        const SectionHeader(title: 'التسجيلات الجديدة يومياً'),
        AppCard(
          child: AdminColumnsChart(
              values: signups,
              labels: labels,
              color: const Color(0xFF7B57E0)),
        ),
        const SectionHeader(title: 'توزيع حالات الطلبات'),
        AppCard(
          child: Column(children: [
            for (final s in OrderStatus.values)
              if ((byStatus[s] ?? 0) > 0)
                AdminBar(
                  label: s.label,
                  value: '${byStatus[s]}',
                  fraction: (byStatus[s] ?? 0) / orders.length,
                  color: switch (s) {
                    OrderStatus.delivered => AppColors.success,
                    OrderStatus.cancelled => AppColors.danger,
                    OrderStatus.pending => AppColors.warning,
                    _ => AppColors.primary,
                  },
                ),
            if (orders.isEmpty) const AdminEmptyLine('لا بيانات بعد'),
          ]),
        ),
        const SectionHeader(title: 'أعلى المحطات مبيعاً'),
        AppCard(
          child: top.isEmpty
              ? const AdminEmptyLine('لا مبيعات بعد')
              : Column(children: [
                  for (final (s, v) in top.take(8))
                    AdminBar(
                        label: s.name,
                        value: adminMoney(v),
                        fraction: v / topMax),
                ]),
        ),
        const SectionHeader(title: 'الطلبات حسب المدينة'),
        AppCard(
          child: cities.isEmpty
              ? const AdminEmptyLine('لا بيانات بعد')
              : Column(children: [
                  for (final e in cities.take(8))
                    AdminBar(
                        label: e.key,
                        value: '${e.value} طلب',
                        fraction: e.value / cityMax,
                        color: AppColors.navy),
                ]),
        ),
      ],
    );
  }
}
