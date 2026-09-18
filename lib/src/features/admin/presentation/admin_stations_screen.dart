import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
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

double _commissionOf(List<Order> orders) =>
    orders
        .where((o) => o.status == OrderStatus.delivered)
        .fold<double>(0, (sum, o) => sum + o.total) *
    0.10;

enum _Filter { all, verified, pending, blocked }

class AdminStationsScreen extends ConsumerStatefulWidget {
  const AdminStationsScreen({super.key});

  @override
  ConsumerState<AdminStationsScreen> createState() =>
      _AdminStationsScreenState();
}

class _AdminStationsScreenState extends ConsumerState<AdminStationsScreen> {
  _Filter _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    final stations = ref.watch(adminStationsProvider).value ?? const <Station>[];
    final orders = ref.watch(adminRecentOrdersProvider).value ?? const <Order>[];

    final verified = stations.where((s) => s.isVerified).length;
    final pending = stations.where((s) => !s.isVerified && !s.blocked).length;
    final totalCommission = _commissionOf(orders);

    final filtered = switch (_filter) {
      _Filter.all => stations,
      _Filter.verified => stations.where((s) => s.isVerified).toList(),
      _Filter.pending =>
        stations.where((s) => !s.isVerified && !s.blocked).toList(),
      _Filter.blocked => stations.where((s) => s.blocked).toList(),
    };

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text('إدارة المحطات',
            style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: AppColors.navy)),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                  child: _Kpi('إجمالي المحطات', '${stations.length}',
                      Icons.storefront, AppColors.primary)),
              const SizedBox(width: 10),
              Expanded(
                  child: _Kpi('الموثّقة', '$verified', Icons.verified,
                      Colors.green)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                  child: _Kpi('قيد المراجعة', '$pending',
                      Icons.hourglass_bottom, Colors.orange)),
              const SizedBox(width: 10),
              Expanded(
                  child: _Kpi('العمولات', '${_money(totalCommission)} د.أ',
                      Icons.percent, Colors.indigo)),
            ],
          ),
          const SizedBox(height: 14),
          _FilterChips(
            filter: _filter,
            onSelect: (f) => setState(() => _filter = f),
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(
                  child: Text('لا توجد محطات',
                      style: TextStyle(color: Colors.grey))),
            )
          else
            for (final s in filtered) _StationRow(station: s),
        ],
      ),
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.label, this.value, this.icon, this.color);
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
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(value,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: AppColors.navy)),
                ),
                Text(label,
                    style: const TextStyle(color: Colors.grey, fontSize: 10),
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

class _FilterChips extends StatelessWidget {
  const _FilterChips({required this.filter, required this.onSelect});
  final _Filter filter;
  final ValueChanged<_Filter> onSelect;

  @override
  Widget build(BuildContext context) {
    Widget chip(String label, _Filter f) {
      final sel = f == filter;
      return Padding(
        padding: const EdgeInsets.only(left: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: sel,
          showCheckmark: false,
          onSelected: (_) => onSelect(f),
          backgroundColor: Colors.white,
          selectedColor: AppColors.navy,
          labelStyle: TextStyle(
              color: sel ? Colors.white : AppColors.navy, fontSize: 12),
          side: BorderSide(color: sel ? AppColors.navy : Colors.grey.shade300),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: true,
      child: Row(
        children: [
          chip('الكل', _Filter.all),
          chip('موثّقة', _Filter.verified),
          chip('قيد المراجعة', _Filter.pending),
          chip('محظورة', _Filter.blocked),
        ],
      ),
    );
  }
}

class _StationRow extends ConsumerWidget {
  const _StationRow({required this.station});
  final Station station;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(adminStationOrdersProvider(station.id));
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
            builder: (_) => AdminStationDetailScreen(station: station)),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _StatusBadge(station: station),
                const Spacer(),
                Expanded(
                  flex: 4,
                  child: Text('محطة ${station.name}',
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: AppColors.navy)),
                ),
                const SizedBox(width: 8),
                const CircleAvatar(
                  radius: 18,
                  backgroundColor: AppColors.background,
                  child:
                      Icon(Icons.water_drop, color: AppColors.primary, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _chip(Icons.receipt_long, '${orders.length} طلب'),
                const SizedBox(width: 8),
                _chip(Icons.star, station.rating.toStringAsFixed(1)),
                const SizedBox(width: 8),
                _chip(Icons.percent,
                    '${_money(_commissionOf(orders))} د.أ'),
                const Spacer(),
                Text(
                    [station.region, station.city]
                        .where((e) => e.isNotEmpty)
                        .join('، '),
                    style: const TextStyle(color: Colors.grey, fontSize: 11)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(IconData icon, String text) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.textSecondary),
          const SizedBox(width: 2),
          Text(text,
              style: const TextStyle(
                  fontSize: 11, color: AppColors.textSecondary)),
        ],
      );
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.station});
  final Station station;

  @override
  Widget build(BuildContext context) {
    final (label, color) = station.blocked
        ? ('محظورة', Colors.red)
        : station.isVerified
            ? ('موثّقة', Colors.green)
            : ('قيد المراجعة', Colors.orange);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20)),
      child: Text(label,
          style: TextStyle(
              color: color, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }
}

// ــــــــــ تفاصيل المحطة ــــــــــ

class AdminStationDetailScreen extends ConsumerWidget {
  const AdminStationDetailScreen({super.key, required this.station});
  final Station station;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // نتابع المحطة لحظياً من قائمة الأدمن لتنعكس الإجراءات فوراً.
    final live = (ref.watch(adminStationsProvider).value ?? const <Station>[])
        .firstWhere((s) => s.id == station.id, orElse: () => station);
    final owner = ref.watch(stationOwnerProvider(live.ownerId)).value;
    final orders = ref.watch(adminStationOrdersProvider(live.id));
    final busy = ref.watch(adminStationActionsProvider).isLoading;
    final actions = ref.read(adminStationActionsProvider.notifier);

    Future<void> run(Future<bool> Function() f, String done) async {
      final ok = await f();
      if (!context.mounted) return;
      showAppSnack(context, ok ? done : 'تعذّر تنفيذ العملية', type: SnackType.error);
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.navy),
        title: Text('محطة ${live.name}',
            style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: AppColors.navy)),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _card(
            title: 'بيانات التواصل',
            icon: Icons.contact_page_outlined,
            child: Column(
              children: [
                _contactRow('المالك',
                    owner?['fullName'] as String? ?? '—', Icons.person_outline),
                _contactRow(
                    'رقم الجوال',
                    (owner?['phone'] as String?)?.isNotEmpty == true
                        ? owner!['phone'] as String
                        : (live.phone.isEmpty ? '—' : live.phone),
                    Icons.phone_outlined,
                    onTap: () => _dial(live.phone.isNotEmpty
                        ? live.phone
                        : (owner?['phone'] as String? ?? ''))),
                _contactRow('البريد الإلكتروني',
                    owner?['email'] as String? ?? '—', Icons.email_outlined),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _SalesCard(orders: orders),
          const SizedBox(height: 14),
          _card(
            title: 'آخر الطلبات',
            icon: Icons.history,
            child: orders.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('لا توجد طلبات',
                        style: TextStyle(color: Colors.grey, fontSize: 12)),
                  )
                : Column(
                    children: [
                      for (final o in orders.take(5))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              Text('${o.total.toStringAsFixed(2)} د.أ',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.primaryDark,
                                      fontSize: 12)),
                              const Spacer(),
                              Text('${o.displayNumber} • ${o.status.label}',
                                  style: const TextStyle(
                                      color: Colors.grey, fontSize: 11)),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 16),
          // إجراءات الإدارة.
          _actionTile(
            'توثيق المحطة',
            Icons.verified,
            Colors.green,
            trailing: Switch(
              value: live.isVerified,
              activeColor: Colors.green,
              onChanged: busy
                  ? null
                  : (v) => run(() => actions.setVerified(live.id, v),
                      v ? 'تم التوثيق' : 'أُلغي التوثيق'),
            ),
          ),
          _actionTile(
            'المتجر مفعّل',
            Icons.storefront,
            AppColors.primary,
            trailing: Switch(
              value: live.isOpen,
              activeColor: AppColors.primary,
              onChanged: busy || live.blocked
                  ? null
                  : (v) => run(() => actions.setActive(live.id, v),
                      v ? 'المتجر مفعّل' : 'المتجر متوقّف'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 50,
            child: ElevatedButton.icon(
              onPressed: busy
                  ? null
                  : () => run(
                      () => actions.setBlocked(live.id, !live.blocked),
                      live.blocked ? 'رُفع الحظر' : 'تم حظر المحطة'),
              icon: Icon(live.blocked ? Icons.lock_open : Icons.block,
                  color: Colors.white),
              label: Text(live.blocked ? 'رفع الحظر' : 'حظر المحطة',
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    live.blocked ? Colors.green.shade600 : Colors.red.shade600,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Future<void> _dial(String phone) async {
    if (phone.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Widget _card(
          {required String title,
          required IconData icon,
          required Widget child}) =>
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(title,
                    style: const TextStyle(
                        color: AppColors.navy,
                        fontWeight: FontWeight.bold,
                        fontSize: 14)),
                const SizedBox(width: 8),
                Icon(icon, color: AppColors.primary, size: 18),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      );

  Widget _contactRow(String label, String value, IconData icon,
          {VoidCallback? onTap}) =>
      InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            children: [
              Icon(icon, size: 18, color: AppColors.primary),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(label,
                      style:
                          const TextStyle(color: Colors.grey, fontSize: 10)),
                  Text(value,
                      style: const TextStyle(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w600,
                          fontSize: 13)),
                ],
              ),
            ],
          ),
        ),
      );

  Widget _actionTile(String label, IconData icon, Color color,
          {required Widget trailing}) =>
      Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Row(
          children: [
            trailing,
            const Spacer(),
            Text(label,
                style: const TextStyle(
                    color: AppColors.navy,
                    fontWeight: FontWeight.w600,
                    fontSize: 13)),
            const SizedBox(width: 8),
            Icon(icon, color: color, size: 20),
          ],
        ),
      );
}

class _SalesCard extends StatelessWidget {
  const _SalesCard({required this.orders});
  final List<Order> orders;

  @override
  Widget build(BuildContext context) {
    // مبيعات آخر 7 أيام.
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final sums = List<double>.filled(7, 0);
    const labels = ['السبت', 'الأحد', 'الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة'];
    for (final o in orders.where((o) => o.status != OrderStatus.cancelled)) {
      final t = o.createdAt;
      if (t == null) continue;
      final days = today.difference(DateTime(t.year, t.month, t.day)).inDays;
      if (days >= 0 && days < 7) sums[6 - days] += o.total;
    }
    final maxV = sums.fold<double>(1, (m, v) => v > m ? v : m);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: const [
              Text('أداء المبيعات (7 أيام)',
                  style: TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.bold,
                      fontSize: 14)),
              SizedBox(width: 8),
              Icon(Icons.bar_chart, color: AppColors.primary, size: 18),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 100,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          height: 80.0 * (sums[i] / maxV).clamp(0.03, 1.0),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(labels[i].substring(0, 3),
                            style: const TextStyle(
                                fontSize: 8, color: Colors.grey)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
