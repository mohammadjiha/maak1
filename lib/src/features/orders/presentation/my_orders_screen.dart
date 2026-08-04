import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../stations/application/station_providers.dart';
import '../application/order_providers.dart';
import '../domain/order.dart';
import 'order_details_screen.dart';
import 'order_tracking_screen.dart';

/// طلبات العميل: الجارية أولاً ثم المنتهية.
class MyOrdersScreen extends ConsumerWidget {
  const MyOrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ordersAsync = ref.watch(myOrdersProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('طلباتي')),
      body: ordersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _Error(message: '$error'),
        data: (orders) {
          if (orders.isEmpty) return const _Empty();

          final open = orders.where((o) => o.status.isOpen).toList();
          final closed = orders.where((o) => !o.status.isOpen).toList();

          return ListView(
            padding: EdgeInsets.fromLTRB(
              context.pagePadding,
              16,
              context.pagePadding,
              24,
            ),
            children: [
              if (open.isNotEmpty) ...[
                const _SectionTitle('طلبات جارية'),
                SizedBox(height: context.scale(10)),
                for (final order in open) ...[
                  _OrderCard(order: order),
                  SizedBox(height: context.scale(12)),
                ],
              ],
              if (closed.isNotEmpty) ...[
                SizedBox(height: context.scale(8)),
                const _SectionTitle('طلبات سابقة'),
                SizedBox(height: context.scale(10)),
                for (final order in closed) ...[
                  _OrderCard(order: order),
                  SizedBox(height: context.scale(12)),
                ],
              ],
            ],
          );
        },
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
          builder: (_) => OrderDetailsScreen(order: order),
        ),
      ),
      child: Container(
        padding: EdgeInsets.all(context.scale(14)),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    order.stationName,
                    style: TextStyle(
                      fontSize: context.scale(15),
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                _StatusChip(status: order.status),
              ],
            ),
            SizedBox(height: context.scale(8)),
            _Timeline(status: order.status),
            SizedBox(height: context.scale(10)),
            Text(
              order.items.map((i) => '${i.name} ×${i.quantity}').join('، '),
              style: const TextStyle(
                fontSize: 12,
                height: 1.6,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) => OrderDetailsScreen(order: order),
                        ),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.border),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text('التفاصيل'),
                  ),
                ),
                if (order.status.isOpen) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => OrderTrackingScreen(order: order),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.location_on, size: 16, color: Colors.white),
                      label: const Text('تتبع الطلب', style: TextStyle(color: Colors.white)),
                    ),
                  ),
                ],
              ],
            ),
            SizedBox(height: context.scale(8)),
            Row(
              children: [
                const Icon(
                  Icons.location_on_outlined,
                  size: 14,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    order.addressLabel,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                Text(
                  '${order.total.toStringAsFixed(2)} د.أ',
                  style: TextStyle(
                    fontSize: context.scale(14),
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryDark,
                  ),
                ),
              ],
            ),
            // الإلغاء متاح قبل بدء التحضير فقط.
            if (order.status == OrderStatus.pending) ...[
              SizedBox(height: context.scale(4)),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => _confirmCancel(context, ref),
                  icon: const Icon(Icons.close, size: 16),
                  label: const Text('إلغاء الطلب'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.red.shade600,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _confirmCancel(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إلغاء الطلب؟'),
        content: Text('سيُلغى طلبك من ${order.stationName}.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('تراجع'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('إلغاء الطلب'),
          ),
        ],
      ),
    );

    if (confirmed ?? false) {
      await ref.read(orderRepositoryProvider).cancel(order.id);
    }
  }
}

/// شريط المراحل: قيد المراجعة ← التحضير ← الطريق ← وصل.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.status});

  final OrderStatus status;

  static const _steps = [
    OrderStatus.pending,
    OrderStatus.preparing,
    OrderStatus.onTheWay,
    OrderStatus.delivered,
  ];

  @override
  Widget build(BuildContext context) {
    if (status == OrderStatus.cancelled) return const SizedBox.shrink();

    final currentIndex = _steps.indexOf(status);

    return Row(
      children: [
        for (var i = 0; i < _steps.length; i++) ...[
          _Dot(done: i <= currentIndex),
          if (i != _steps.length - 1)
            Expanded(
              child: Container(
                height: 2,
                color: i < currentIndex
                    ? AppColors.primary
                    : AppColors.dotInactive,
              ),
            ),
        ],
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.done});

  final bool done;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        color: done ? AppColors.primary : AppColors.surface,
        shape: BoxShape.circle,
        border: Border.all(
          color: done ? AppColors.primary : AppColors.dotInactive,
          width: 2,
        ),
      ),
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
      OrderStatus.onTheWay => Colors.blue.shade700,
      OrderStatus.delivered => Colors.green.shade700,
      OrderStatus.cancelled => Colors.red.shade600,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        title,
        style: TextStyle(
          fontSize: context.scale(16),
          fontWeight: FontWeight.w800,
          color: AppColors.textPrimary,
        ),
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
          Icon(
            Icons.receipt_long_outlined,
            size: 56,
            color: AppColors.dotInactive,
          ),
          SizedBox(height: 14),
          Text(
            'لا توجد طلبات بعد',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          SizedBox(height: 6),
          Text(
            'اطلب من أقرب محطة وستظهر طلباتك هنا',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _Error extends StatelessWidget {
  const _Error({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            const Text('تعذّر تحميل الطلبات'),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}
