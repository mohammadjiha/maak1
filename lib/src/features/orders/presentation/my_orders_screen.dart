import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/prefs/hidden_items.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_dialogs.dart';
import '../../../core/ui/app_errors.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/ds.dart';
import '../../../core/ui/paged_list.dart';
import '../../../core/ui/skeletons.dart';
import '../../alerts/presentation/alerts_bell_button.dart';
import '../../auth/application/auth_providers.dart';
import '../../chat/application/chat_providers.dart';
import '../../chat/domain/chat_message.dart';
import '../../home/presentation/customer_shell.dart';
import '../../stations/application/cart_providers.dart';
import '../../stations/application/review_providers.dart';
import '../../stations/application/station_providers.dart';
import '../../stations/presentation/rate_station_sheet.dart';
import '../../stations/presentation/station_detail_screen.dart';
import '../application/order_providers.dart';
import '../domain/order.dart';
import 'chat_screen.dart';
import 'order_details_screen.dart';
import 'order_tracking_screen.dart';
import 'widgets/order_ui.dart';

/// طلبات العميل بتبويبين: الجارية والسابقة — تُعرض 5 وتُحمَّل 5 مع التمرير،
/// ويمكن حذف المنتهية من القائمة (فردياً بالسحب أو بالتحديد المتعدد).
class MyOrdersScreen extends ConsumerStatefulWidget {
  const MyOrdersScreen({super.key});

  @override
  ConsumerState<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends ConsumerState<MyOrdersScreen> {
  /// التبويب الذي اختاره العميل؛ null = تلقائي (الجارية إن وُجدت).
  int? _tab;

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
          const SizedBox(width: 8),
        ],
      ),
      body: ordersAsync.when(
        loading: () => const SkeletonList(),
        error: (error, _) => AppErrorView(
          error: error,
          title: 'تعذّر تحميل الطلبات',
          onRetry: () => ref.invalidate(myOrdersProvider),
        ),
        data: (orders) {
          if (orders.isEmpty) {
            return const _Empty(
              title: 'لا توجد طلبات بعد',
              subtitle: 'اطلب من أقرب محطة وستظهر طلباتك هنا',
              showCta: true,
            );
          }

          // الطلبات المنتهية التي حذفها العميل من قائمته تبقى محفوظة للمحطة
          // والإدارة، وتختفي من عنده فقط.
          final hidden = ref.watch(hiddenItemsProvider(kHiddenCustomerOrders));
          final open = orders.where((o) => o.status.isOpen).toList();
          final closed = orders
              .where((o) => !o.status.isOpen && !hidden.contains(o.id))
              .toList();
          final tab = _tab ?? (open.isNotEmpty ? 0 : 1);
          final hiddenCtrl = ref.read(hiddenItemsControllerProvider.notifier);

          return PagedList<Order>(
            resetKey: tab,
            items: tab == 0 ? open : closed,
            idOf: (o) => o.id,
            padding: EdgeInsets.fromLTRB(
                context.pagePadding, 4, context.pagePadding, 0),
            onRefresh: () async => ref.invalidate(myOrdersProvider),
            header: [
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SegmentedTabs(
                  labels: [
                    open.isEmpty ? 'الجارية' : 'الجارية (${open.length})',
                    closed.isEmpty ? 'السابقة' : 'السابقة (${closed.length})',
                  ],
                  index: tab,
                  onChanged: (i) => setState(() => _tab = i),
                ),
              ),
            ],
            empty: tab == 0
                ? const _Empty(
                    title: 'لا طلبات جارية',
                    subtitle: 'كل طلباتك وصلت. عطشان؟ اطلب من جديد.',
                    showCta: true,
                  )
                : const _Empty(
                    title: 'لا طلبات سابقة',
                    subtitle: 'الطلبات المكتملة والملغاة تظهر هنا.',
                  ),
            itemBuilder: (_, order) => _OrderCard(order: order),
            // الحذف للطلبات المنتهية فقط: الجارية تبقى ظاهرة لمتابعتها.
            action: tab == 1
                ? ListBulkAction<Order>(
                    run: (items) => hiddenCtrl.hideAll(
                        kHiddenCustomerOrders, items.map((o) => o.id)),
                    undo: (items) => hiddenCtrl.unhideAll(
                        kHiddenCustomerOrders, items.map((o) => o.id)),
                    doneMessage: (n) => n == 1
                        ? 'انحذف الطلب من قائمتك'
                        : 'انحذف $n طلبات من قائمتك',
                  )
                : null,
          );
        },
      ),
    );
  }

  Future<void> _createTestOrder(BuildContext context, WidgetRef ref) async {
    final ok = await ref.read(createTestOrderProvider.notifier).create();
    if (!context.mounted) return;
    showAppSnack(
        context, ok ? 'تم إنشاء طلب تجريبي ✓' : 'تعذّر إنشاء الطلب التجريبي');
  }
}

class _OrderCard extends ConsumerWidget {
  const _OrderCard({required this.order});

  final Order order;

  void _openDetails(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => OrderDetailsScreen(order: order)),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = order.status;
    final reviewed = status == OrderStatus.delivered &&
        ref.watch(reviewedOrderIdsProvider(order.stationId)).contains(order.id);
    final date = shortOrderDate(order.createdAt);

    return AppCard(
      onTap: () => _openDetails(context),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const WaterThumb(size: 46, radius: 13),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.stationName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [order.displayNumber, if (date.isNotEmpty) date]
                          .join(' · '),
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OrderStatusBadge(status: status),
            ],
          ),
          if (status.isOpen) ...[
            const SizedBox(height: 14),
            OrderProgressBar(status: status),
          ],
          // سبب الإلغاء (من ألغى ولماذا) — بدل «ملغى» بلا تفسير.
          if (status == OrderStatus.cancelled) _CancelNote(order: order),
          // طلب ما زال بانتظار رد المحطة منذ مدة: نقترح خطوة تالية.
          if (status == OrderStatus.pending) _PendingTooLong(order: order),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    order.items
                        .map((i) => '${i.name} ×${i.quantity}')
                        .join('، '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${order.total.toStringAsFixed(2)} د.أ',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ..._actions(context, ref, reviewed: reviewed),
        ],
      ),
    );
  }

  List<Widget> _actions(BuildContext context, WidgetRef ref,
      {required bool reviewed}) {
    final status = order.status;
    const h = Size.fromHeight(44);

    // عند وصول المركبة: تأكيد الاستلام هو الفعل الأهم.
    if (status == OrderStatus.arrived) {
      return [
        ElevatedButton.icon(
          onPressed: () => _confirmDelivery(context, ref),
          icon: const Icon(Icons.check_circle_rounded, size: 19),
          label: const Text('تأكيد استلام الطلب'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.successInk,
            minimumSize: h,
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => OrderTrackingScreen(order: order))),
          icon: const Icon(Icons.near_me_outlined, size: 18),
          label: const Text('عرض على الخريطة'),
          style: OutlinedButton.styleFrom(minimumSize: h),
        ),
      ];
    }

    if (status.isOpen) {
      return [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _openDetails(context),
                style: OutlinedButton.styleFrom(minimumSize: h),
                child: const Text('التفاصيل'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => OrderTrackingScreen(order: order))),
                icon: const Icon(Icons.near_me_rounded, size: 18),
                label: const Text('تتبّع الطلب'),
                style: ElevatedButton.styleFrom(minimumSize: h),
              ),
            ),
          ],
        ),
        // الإلغاء متاح قبل بدء التحضير فقط.
        if (status == OrderStatus.pending)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => _confirmCancel(context, ref),
              icon: const Icon(Icons.close_rounded, size: 17),
              label: const Text('إلغاء الطلب'),
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            ),
          ),
      ];
    }

    // طلبات منتهية: إعادة الطلب + التقييم (مرة واحدة لكل طلب).
    final reorder = FilledButton.icon(
      onPressed: () => _reorder(context, ref),
      icon: const Icon(Icons.replay_rounded, size: 18),
      label: const Text('اطلب مجدداً'),
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.water50,
        foregroundColor: AppColors.primaryDark,
        minimumSize: h,
      ),
    );

    if (status == OrderStatus.delivered && !reviewed) {
      return [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => showRateStationSheet(
                  context,
                  stationId: order.stationId,
                  stationName: order.stationName,
                  orderId: order.id,
                ),
                icon: const Icon(Icons.star_border_rounded,
                    size: 19, color: AppColors.star),
                label: const Text('قيّم المحطة'),
                style: OutlinedButton.styleFrom(minimumSize: h),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: reorder),
          ],
        ),
      ];
    }

    return [
      if (reviewed)
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              Icon(Icons.check_circle_rounded,
                  size: 16, color: AppColors.success),
              SizedBox(width: 6),
              Text('قيّمت هذا الطلب، شكراً لك',
                  style:
                      TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ],
          ),
        ),
      reorder,
    ];
  }

  /// يفتح المحطة ويملأ السلة بنفس المنتجات المتوفرة حالياً وبأسعارها الحالية.
  Future<void> _reorder(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(stationRepositoryProvider);
    try {
      final station = await repo
          .watchOne(order.stationId)
          .first
          .timeout(const Duration(seconds: 10));
      if (station == null || station.blocked) {
        if (context.mounted) {
          showAppSnack(context, 'هذه المحطة لم تعد متاحة على غيث.',
              type: SnackType.error);
        }
        return;
      }
      // من الخادم لا من كاش الجهاز: إعادة الطلب تضيف للسلة بأسعار اليوم.
      final products = (await repo
              .fetchProducts(order.stationId)
              .timeout(const Duration(seconds: 10)))
          .where((p) => p.published && p.isAvailable)
          .toList();

      final cart = ref.read(cartProvider(order.stationId).notifier);
      var missing = 0;
      for (final item in order.items) {
        final matches = products.where((p) => p.id == item.productId);
        if (matches.isEmpty) {
          missing++;
          continue;
        }
        cart.setQuantity(matches.first, item.quantity);
      }

      if (!context.mounted) return;
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => StationDetailScreen(initialStation: station)));
      showAppSnack(
        context,
        missing == 0
            ? 'أضفنا طلبك السابق للسلة — راجعه وأكّد.'
            : 'أضفنا المتوفر للسلة؛ $missing منتج لم يعد متوفراً.',
        type: missing == 0 ? SnackType.success : SnackType.info,
      );
    } on TimeoutException {
      if (context.mounted) {
        showAppSnack(context, 'الاتصال بطيء، حاول مرة ثانية.',
            type: SnackType.error);
      }
    } catch (e) {
      if (context.mounted) {
        showAppSnack(context, friendlyError(e), type: SnackType.error);
      }
    }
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
    final ok = await ref
        .read(orderActionsProvider.notifier)
        .cancelByCustomer(order.id);
    if (!context.mounted) return;
    if (ok) {
      showAppSnack(context, 'تم إلغاء الطلب', type: SnackType.success);
      return;
    }
    // الحالة الأشيع: المحطة قبلت الطلب في نفس اللحظة فرفضت القواعد الإلغاء.
    final err = '${ref.read(orderActionsProvider).error}';
    showAppSnack(
      context,
      err.contains('permission-denied')
          ? 'المحطة قبلت طلبك للتو، فما عاد ممكناً إلغاؤه من التطبيق. تواصل مع المحطة إن احتجت.'
          : 'تعذّر إلغاء الطلب. ${friendlyError(ref.read(orderActionsProvider).error)}',
      type: SnackType.error,
    );
  }

  Future<void> _confirmDelivery(BuildContext context, WidgetRef ref) async {
    final ok =
        await ref.read(orderActionsProvider.notifier).confirmDelivery(order.id);
    if (!context.mounted) return;
    showAppSnack(
      context,
      ok ? 'تم تأكيد استلام طلبك، شكراً لك' : 'تعذّر تأكيد الاستلام',
      type: ok ? SnackType.success : SnackType.error,
    );
  }
}

/// سطر يوضّح من ألغى الطلب ولماذا.
class _CancelNote extends StatelessWidget {
  const _CancelNote({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final text = order.cancelledByCustomer
        ? 'ألغيت هذا الطلب'
        : order.cancelledByAdmin
            ? 'ألغته إدارة غيث${(order.cancelReason ?? '').isEmpty ? '' : ': ${order.cancelReason}'}'
        : order.cancelledBySystem
            ? 'أُلغي تلقائياً: ${order.cancelReason ?? 'لم تردّ المحطة في الوقت المحدد'}'
            : 'ألغته المحطة${(order.cancelReason ?? '').isEmpty ? '' : ': ${order.cancelReason}'}';
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded,
              size: 16, color: AppColors.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                  fontSize: 12.5, height: 1.5, color: AppColors.dangerInk),
            ),
          ),
        ],
      ),
    );
  }
}

/// بعد ١٠ دقائق بلا رد من المحطة: نوضّح الوضع ونعرض مراسلتها.
class _PendingTooLong extends ConsumerWidget {
  const _PendingTooLong({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final created = order.createdAt;
    if (created == null) return const SizedBox.shrink();
    final mins = DateTime.now().difference(created).inMinutes;
    if (mins < 10) return const SizedBox.shrink();
    final uid = ref.watch(authStateProvider).value;

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 4),
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'المحطة لم تردّ على طلبك منذ $mins دقيقة. تقدر تراسلها، أو تلغي '
            'الطلب وتطلب من محطة ثانية.',
            style: const TextStyle(
                fontSize: 12.5, height: 1.5, color: AppColors.warningInk),
          ),
          if (uid != null)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ChatScreen(
                      threadPath: stationThreadPath(order.stationId, uid),
                      title: 'محطة ${order.stationName}',
                      role: ChatRole.customer,
                    ),
                  ),
                ),
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                label: const Text('مراسلة المحطة'),
              ),
            ),
        ],
      ),
    );
  }
}

class _Empty extends ConsumerWidget {
  const _Empty({
    required this.title,
    required this.subtitle,
    this.showCta = false,
  });

  final String title;
  final String subtitle;
  final bool showCta;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: const BoxDecoration(
                color: AppColors.water50,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.receipt_long_rounded,
                  size: 42, color: AppColors.primary),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            if (showCta) ...[
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: () =>
                    ref.read(customerTabIndexProvider.notifier).select(0),
                icon: const Icon(Icons.water_drop_rounded, size: 18),
                label: const Text('تصفّح المحطات'),
                style: ElevatedButton.styleFrom(minimumSize: const Size(0, 48)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
