import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/prefs/hidden_items.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_errors.dart';
import '../../../core/ui/paged_list.dart';
import '../../../core/ui/skeletons.dart';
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
      ),
      body: ordersAsync.when(
        loading: () => const SkeletonList(),
        error: (e, _) => AppErrorView(
          error: e,
          title: 'تعذّر تحميل السجل',
          onRetry: () => ref.invalidate(myOrdersProvider),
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
          final hiddenCtrl = ref.read(hiddenItemsControllerProvider.notifier);

          return PagedList<Order>(
            resetKey: _range,
            items: filtered,
            idOf: (o) => o.id,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            spacing: 10,
            header: [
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
                          onSelected: (_) => setState(() => _range = r),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            empty: const Padding(
              padding: EdgeInsets.symmetric(vertical: 30),
              child: Text('لا مدفوعات في هذه الفترة',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary)),
            ),
            itemBuilder: (_, o) => _PaymentTile(order: o),
            action: ListBulkAction<Order>(
              run: (items) =>
                  hiddenCtrl.hideAll('payments', items.map((o) => o.id)),
              undo: (items) =>
                  hiddenCtrl.unhideAll('payments', items.map((o) => o.id)),
              doneMessage: (n) =>
                  n == 1 ? 'انحذفت الدفعة من السجل' : 'انحذفت $n دفعات من السجل',
            ),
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
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppShadows.sm,
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: AppColors.background,
            child: Icon(
              cancelled ? Icons.cancel_outlined : Icons.receipt_long,
              color: cancelled ? AppColors.danger : AppColors.primaryDark,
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
                        color: AppColors.textSecondary, fontSize: 11)),
                Text(_date(order.createdAt),
                    style: TextStyle(
                        color: AppColors.textSecondary, fontSize: 10)),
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
                          ? AppColors.textTertiary
                          : AppColors.primaryDark,
                      fontWeight: FontWeight.bold,
                      fontSize: 14)),
              Text(order.status.label,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 10)),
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
          Icon(Icons.history, size: 56, color: AppColors.textTertiary),
          SizedBox(height: 12),
          Text('لا توجد مدفوعات بعد',
              style: TextStyle(fontWeight: FontWeight.w700)),
          SizedBox(height: 6),
          Text('ستظهر هنا مدفوعات طلباتك',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}
