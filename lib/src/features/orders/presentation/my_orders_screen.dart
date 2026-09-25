import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/app_dialogs.dart';
import '../../../core/ui/skeletons.dart';
import '../../alerts/presentation/alerts_bell_button.dart';
import '../../stations/application/station_providers.dart';
import '../../stations/presentation/rate_station_sheet.dart';
import '../application/order_providers.dart';
import '../domain/order.dart';
import 'order_details_screen.dart';
import 'order_tracking_screen.dart';

/// طلبات العميل: الجارية أولاً ثم المنتهية.
class MyOrdersScreen extends ConsumerStatefulWidget {
  const MyOrdersScreen({super.key});

  @override
  ConsumerState<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends ConsumerState<MyOrdersScreen> {
  static const _pageStep = 5;
  int _pastLimit = _pageStep;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    // تحميل تلقائي لخمسة طلبات إضافية عند الاقتراب من نهاية القائمة.
    _scroll.addListener(() {
      if (_scroll.position.pixels >=
          _scroll.position.maxScrollExtent - 240) {
        _loadMoreIfPossible();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  int _lastClosedCount = 0;
  void _loadMoreIfPossible() {
    if (_pastLimit < _lastClosedCount) {
      setState(() => _pastLimit += _pageStep);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ordersAsync = ref.watch(myOrdersProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('طلباتي'),
        actions: [
          // زر الطلب التجريبي للتطوير فقط، يُخفى في النسخة المنشورة.
          if (kDebugMode)
            IconButton(
              tooltip: 'إنشاء طلب تجريبي',
              icon: const Icon(Icons.science_outlined),
              onPressed: () => _createTestOrder(context, ref),
            ),
          const AlertsBellButton(),
        ],
      ),
      body: ordersAsync.when(
        loading: () => const SkeletonList(),
        error: (error, _) => _Error(message: '$error'),
        data: (orders) {
          if (orders.isEmpty) return const _Empty();

          final open = orders.where((o) => o.status.isOpen).toList();
          final closedAll = orders.where((o) => !o.status.isOpen).toList();
          _lastClosedCount = closedAll.length;
          final closed = closedAll.take(_pastLimit).toList();
          final hasMore = closedAll.length > _pastLimit;

          return ListView(
            controller: _scroll,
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
              if (closedAll.isNotEmpty) ...[
                SizedBox(height: context.scale(8)),
                const _SectionTitle('طلبات سابقة'),
                SizedBox(height: context.scale(10)),
                for (final order in closed) ...[
                  _OrderCard(order: order),
                  SizedBox(height: context.scale(12)),
                ],
                // مؤشّر تحميل يظهر أثناء الاقتراب من النهاية (تحميل تلقائي 5).
                if (hasMore)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _createTestOrder(BuildContext context, WidgetRef ref) async {
    final ok = await ref.read(createTestOrderProvider.notifier).create();
    if (!context.mounted) return;
    showAppSnack(context, ok
              ? 'تم إنشاء طلب تجريبي ✓'
              : 'تعذّر إنشاء الطلب التجريبي');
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
            // عند وصول المركبة: زر تأكيد الاستلام يحوّل الطلب إلى "تم التوصيل".
            if (order.status == OrderStatus.arrived) ...[
              SizedBox(height: context.scale(10)),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => _confirmDelivery(context, ref),
                  icon: const Icon(Icons.check_circle,
                      size: 18, color: Colors.white),
                  label: const Text('تأكيد استلام الطلب',
                      style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade600,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
            // بعد التوصيل: يقدر العميل يقيّم المحطة.
            if (order.status == OrderStatus.delivered) ...[
              SizedBox(height: context.scale(10)),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => showRateStationSheet(
                    context,
                    stationId: order.stationId,
                    stationName: order.stationName,
                  ),
                  icon: const Icon(Icons.star_border,
                      size: 18, color: Colors.amber),
                  label: const Text('قيّم المحطة',
                      style: TextStyle(color: AppColors.textPrimary)),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Colors.amber.shade400),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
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
    final confirmed = await confirmAction(
      context,
      title: 'إلغاء الطلب؟',
      message: 'سيُلغى طلبك من ${order.stationName} ولا يمكن التراجع.',
      confirmLabel: 'إلغاء الطلب',
      cancelLabel: 'تراجع',
      icon: Icons.cancel_outlined,
    );
    if (!confirmed) return;
    await ref.read(orderRepositoryProvider).cancel(order.id);
    if (context.mounted) {
      showAppSnack(context, 'تم إلغاء الطلب', type: SnackType.success);
    }
  }

  Future<void> _confirmDelivery(BuildContext context, WidgetRef ref) async {
    final ok =
        await ref.read(orderActionsProvider.notifier).confirmDelivery(order.id);
    if (!context.mounted) return;
    showAppSnack(context, ok ? 'تم تأكيد استلام طلبك، شكراً لك' : 'تعذّر تأكيد الاستلام');
  }
}

/// شريط المراحل الخمس: تم الطلب ← التجهيز ← جاهز ← الطريق ← تم التوصيل.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.status});

  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    if (status == OrderStatus.cancelled) return const SizedBox.shrink();

    final currentIndex = status.stepIndex;
    const stepCount = 5;

    return Row(
      children: [
        for (var i = 0; i < stepCount; i++) ...[
          _Dot(done: i <= currentIndex),
          if (i != stepCount - 1)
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
