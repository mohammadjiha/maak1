import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../alerts/presentation/alerts_bell_button.dart';
import '../../stations/application/station_owner_providers.dart';
import '../../reports/application/reports_providers.dart';
import '../application/order_providers.dart';
import '../domain/order.dart';
import 'owner_order_details_screen.dart';

class OwnerOrdersScreen extends ConsumerWidget {
  const OwnerOrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stationId = ref.watch(ownerStationIdProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('الطلبات',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
        actions: const [AlertsBellButton()],
      ),
      body: stationId == null
          ? const _NoStation()
          : const _OrdersList(),
    );
  }
}

/// نطاق تاريخي لتصفية الطلبات المنتهية (الأرشيف) وتخفيف الحمل.
enum _Range {
  today('اليوم'),
  week('٧ أيام'),
  month('٣٠ يوم'),
  all('الكل');

  const _Range(this.label);
  final String label;

  DateTime? get cutoff => switch (this) {
        _Range.today => DateTime(
            DateTime.now().year, DateTime.now().month, DateTime.now().day),
        _Range.week => DateTime.now().subtract(const Duration(days: 7)),
        _Range.month => DateTime.now().subtract(const Duration(days: 30)),
        _Range.all => null,
      };
}

class _OrdersList extends ConsumerStatefulWidget {
  const _OrdersList();

  @override
  ConsumerState<_OrdersList> createState() => _OrdersListState();
}

class _OrdersListState extends ConsumerState<_OrdersList> {
  static const _pageStep = 25;
  _Range _range = _Range.month; // نعرض آخر شهر افتراضياً لتخفيف السجلات.
  int _doneLimit = _pageStep;

  @override
  Widget build(BuildContext context) {
    final ordersAsync = ref.watch(stationOrdersProvider);

    return ordersAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('تعذّر تحميل الطلبات\n$e',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey)),
        ),
      ),
      data: (orders) {
        if (orders.isEmpty) return const _EmptyOrders();

        final incoming =
            orders.where((o) => o.status == OrderStatus.pending).toList();
        final active = orders
            .where((o) =>
                o.status != OrderStatus.pending && o.status.isOpen)
            .toList();
        // المنتهية (الأرشيف): تُصفّى بالتاريخ ثم تُعرض على دفعات.
        final cutoff = _range.cutoff;
        final doneAll = orders
            .where((o) => !o.status.isOpen)
            .where((o) =>
                cutoff == null ||
                (o.createdAt != null && o.createdAt!.isAfter(cutoff)))
            .toList();
        final doneVisible = doneAll.take(_doneLimit).toList();

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (incoming.isNotEmpty) ...[
              _Header('طلبات جديدة', count: incoming.length, highlight: true),
              for (final o in incoming) _OrderCard(order: o),
              const SizedBox(height: 8),
            ],
            if (active.isNotEmpty) ...[
              _Header('قيد التنفيذ', count: active.length),
              for (final o in active) _OrderCard(order: o),
              const SizedBox(height: 8),
            ],
            _Header('منتهية (الأرشيف)', count: doneAll.length),
            _rangeChips(),
            const SizedBox(height: 8),
            if (doneVisible.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Text('لا طلبات منتهية في هذه الفترة',
                      style: TextStyle(color: AppColors.textSecondary)),
                ),
              )
            else ...[
              for (final o in doneVisible) _OrderCard(order: o),
              if (doneAll.length > _doneLimit)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        setState(() => _doneLimit += _pageStep),
                    icon: const Icon(Icons.expand_more),
                    label: Text(
                        'تحميل المزيد (${doneAll.length - _doneLimit} متبقٍّ)'),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }

  Widget _rangeChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: true,
      child: Row(
        children: [
          for (final r in _Range.values)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: ChoiceChip(
                label: Text(r.label),
                selected: _range == r,
                onSelected: (_) => setState(() {
                  _range = r;
                  _doneLimit = _pageStep; // نعيد ضبط الصفحة عند تغيير الفترة.
                }),
              ),
            ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.title, {required this.count, this.highlight = false});
  final String title;
  final int count;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: highlight
                  ? AppColors.primary
                  : Colors.grey.shade300,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text('$count',
                style: TextStyle(
                    color: highlight ? Colors.white : AppColors.navy,
                    fontSize: 12,
                    fontWeight: FontWeight.bold)),
          ),
          Text(title,
              style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 15,
                  fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

class _OrderCard extends ConsumerWidget {
  const _OrderCard({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => OwnerOrderDetailsScreen(order: order),
        ),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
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
                _StatusChip(status: order.status),
                const Spacer(),
                Expanded(
                  child: Text(
                    order.customerName.isEmpty ? 'العميل' : order.customerName,
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: AppColors.navy),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              order.items.map((i) => '${i.name} ×${i.quantity}').join('، '),
              textAlign: TextAlign.right,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Colors.grey, fontSize: 12, height: 1.6),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${order.total.toStringAsFixed(2)} د.أ',
                    style: const TextStyle(
                        color: AppColors.primaryDark,
                        fontWeight: FontWeight.bold,
                        fontSize: 14)),
                Text(order.displayNumber,
                    style:
                        const TextStyle(color: Colors.grey, fontSize: 11)),
              ],
            ),
            // أزرار القبول/الرفض تظهر للطلبات الجديدة فقط.
            if (order.status == OrderStatus.pending) ...[
              const Divider(height: 20),
              _AcceptRejectRow(order: order),
            ],
          ],
        ),
      ),
    );
  }
}

class _AcceptRejectRow extends ConsumerWidget {
  const _AcceptRejectRow({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(orderActionsProvider).isLoading;

    Future<void> run(Future<bool> Function() action, String done) async {
      final ok = await action();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ok ? done : 'تعذّر تنفيذ العملية')),
      );
    }

    final actions = ref.read(orderActionsProvider.notifier);

    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: busy
                ? null
                : () => run(() => actions.reject(order.id), 'تم رفض الطلب'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red.shade600,
              side: BorderSide(color: Colors.red.shade300),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('رفض'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 2,
          child: ElevatedButton(
            onPressed: busy
                ? null
                : () => run(() => actions.acceptAndPrepare(order.id),
                    'تم قبول الطلب وبدء التجهيز'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.navy,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('قبول الطلب',
                style: TextStyle(color: Colors.white)),
          ),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});
  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      OrderStatus.pending => Colors.orange.shade700,
      OrderStatus.preparing => AppColors.primaryDark,
      OrderStatus.ready => Colors.teal.shade600,
      OrderStatus.onTheWay => Colors.blue.shade700,
      OrderStatus.arrived => Colors.indigo.shade600,
      OrderStatus.delivered => Colors.green.shade700,
      OrderStatus.cancelled => Colors.red.shade600,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(status.label,
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w700, color: color)),
    );
  }
}

class _EmptyOrders extends StatelessWidget {
  const _EmptyOrders();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.inbox_outlined, size: 56, color: Colors.grey),
          SizedBox(height: 12),
          Text('لا توجد طلبات بعد',
              style: TextStyle(fontWeight: FontWeight.w700)),
          SizedBox(height: 6),
          Text('ستظهر طلبات العملاء هنا فور وصولها',
              style: TextStyle(fontSize: 12, color: Colors.grey)),
        ],
      ),
    );
  }
}

/// يظهر عندما لا تكون هناك محطة مرتبطة بالحساب بعد.
class _NoStation extends ConsumerWidget {
  const _NoStation();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(createStationProvider).isLoading;

    Future<void> create() async {
      final ok = await ref.read(createStationProvider.notifier).create();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok
              ? 'تم إنشاء محطتك، صارت ظاهرة للعملاء'
              : 'تعذّر إنشاء المحطة، حاول مجدداً'),
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.storefront_outlined,
                size: 64, color: AppColors.primary),
            const SizedBox(height: 16),
            const Text('أنشئ محطتك لاستقبال الطلبات',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text(
              'سننشئ لك محطة حقيقية بمنتجات مبدئية، وتظهر مباشرة لكل العملاء القريبين لاستقبال طلباتهم.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey, fontSize: 13),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: busy ? null : create,
                icon: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.add_business, color: Colors.white),
                label: Text(busy ? 'جارٍ الإنشاء...' : 'أنشئ محطتي',
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
