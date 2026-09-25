import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/prefs/hidden_items.dart';
import '../../../core/theme/app_colors.dart';
import '../../orders/application/order_providers.dart';
import '../../orders/domain/order.dart';

/// سجل مدفوعات العميل — مشتقّ من طلباته في Firebase (كل طلب دفعة).
class PaymentHistoryScreen extends ConsumerStatefulWidget {
  const PaymentHistoryScreen({super.key});

  @override
  ConsumerState<PaymentHistoryScreen> createState() =>
      _PaymentHistoryScreenState();
}

/// نطاق تاريخي لتصفية سجل المدفوعات.
enum _Range {
  all('الكل'),
  week('٧ أيام'),
  month('٣٠ يوم'),
  year('سنة');

  const _Range(this.label);
  final String label;

  DateTime? get cutoff => switch (this) {
        _Range.all => null,
        _Range.week => DateTime.now().subtract(const Duration(days: 7)),
        _Range.month => DateTime.now().subtract(const Duration(days: 30)),
        _Range.year => DateTime.now().subtract(const Duration(days: 365)),
      };
}

class _PaymentHistoryScreenState extends ConsumerState<PaymentHistoryScreen> {
  static const _pageStep = 20;
  int _limit = _pageStep;
  _Range _range = _Range.all;

  @override
  Widget build(BuildContext context) {
    final ordersAsync = ref.watch(myOrdersProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('سجل المدفوعات',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: ordersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('تعذّر تحميل السجل\n$e',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey)),
          ),
        ),
        data: (orders) {
          if (orders.isEmpty) return const _Empty();
          final hidden = ref.watch(hiddenItemsProvider('payments'));
          final cutoff = _range.cutoff;
          final filtered = orders
              .where((o) => !hidden.contains(o.id))
              .where((o) =>
                  cutoff == null ||
                  (o.createdAt != null && o.createdAt!.isAfter(cutoff)))
              .toList();
          final paid = filtered
              .where((o) => o.status != OrderStatus.cancelled)
              .toList();
          final total =
              paid.fold<double>(0, (sum, o) => sum + o.total);
          final visible = filtered.take(_limit).toList();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _SummaryCard(count: paid.length, total: total),
              const SizedBox(height: 12),
              SingleChildScrollView(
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
                            _limit = _pageStep;
                          }),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (visible.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 30),
                  child: Center(
                    child: Text('لا مدفوعات في هذه الفترة',
                        style: TextStyle(color: AppColors.textSecondary)),
                  ),
                )
              else ...[
                for (final o in visible) ...[
                  Dismissible(
                    key: ValueKey(o.id),
                    direction: DismissDirection.endToStart,
                    onDismissed: (_) => ref
                        .read(hiddenItemsProvider('payments').notifier)
                        .hide(o.id),
                    background: Container(
                      alignment: AlignmentDirectional.centerStart,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      decoration: BoxDecoration(
                        color: Colors.red.shade400,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.delete_outline,
                          color: Colors.white),
                    ),
                    child: _PaymentTile(order: o),
                  ),
                  const SizedBox(height: 10),
                ],
                if (filtered.length > _limit)
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _limit += _pageStep),
                    icon: const Icon(Icons.expand_more),
                    label: Text(
                        'تحميل المزيد (${filtered.length - _limit} متبقٍّ)'),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.count, required this.total});
  final int count;
  final double total;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.navy, AppColors.navy.withValues(alpha: 0.85)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('عدد المدفوعات',
                  style: TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 4),
              Text('$count',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold)),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text('الإجمالي المدفوع',
                  style: TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 4),
              Text('${total.toStringAsFixed(2)} د.أ',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold)),
            ],
          ),
        ],
      ),
    );
  }
}

class _PaymentTile extends StatelessWidget {
  const _PaymentTile({required this.order});
  final Order order;

  String _date(DateTime? d) {
    if (d == null) return '';
    final l = d.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${l.year}/${two(l.month)}/${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final cancelled = order.status == OrderStatus.cancelled;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: AppColors.background,
            child: Icon(
              cancelled ? Icons.cancel_outlined : Icons.receipt_long,
              color: cancelled ? Colors.red.shade400 : AppColors.primaryDark,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('محطة ${order.stationName}',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: AppColors.navy)),
                const SizedBox(height: 2),
                Text('${order.paymentMethod.label} • ${order.displayNumber}',
                    style: TextStyle(
                        color: Colors.grey.shade600, fontSize: 11)),
                Text(_date(order.createdAt),
                    style: TextStyle(
                        color: Colors.grey.shade500, fontSize: 10)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${order.total.toStringAsFixed(2)} د.أ',
                  style: TextStyle(
                      decoration:
                          cancelled ? TextDecoration.lineThrough : null,
                      color: cancelled
                          ? Colors.grey
                          : AppColors.primaryDark,
                      fontWeight: FontWeight.bold,
                      fontSize: 14)),
              Text(order.status.label,
                  style: const TextStyle(color: Colors.grey, fontSize: 10)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.history, size: 56, color: Colors.grey),
          SizedBox(height: 12),
          Text('لا توجد مدفوعات بعد',
              style: TextStyle(fontWeight: FontWeight.w700)),
          SizedBox(height: 6),
          Text('ستظهر هنا مدفوعات طلباتك',
              style: TextStyle(fontSize: 12, color: Colors.grey)),
        ],
      ),
    );
  }
}
