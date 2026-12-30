import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/device/device_id.dart';
import '../../../core/prefs/hidden_items.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_errors.dart';
import '../../../core/ui/ds.dart';
import '../../../core/ui/paged_list.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/skeletons.dart';
import '../../alerts/presentation/alerts_bell_button.dart';
import '../../stations/application/station_owner_providers.dart';
import '../../reports/application/reports_providers.dart';
import '../application/order_providers.dart';
import '../domain/order.dart';
import '../../chat/application/chat_providers.dart';
import '../../chat/domain/chat_message.dart';
import 'batch_delivery_screen.dart';
import 'owner_chats_screen.dart';
import 'owner_order_details_screen.dart';
import 'widgets/cancel_reason_sheet.dart';
import 'widgets/order_ui.dart';

class OwnerOrdersScreen extends ConsumerWidget {
  const OwnerOrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stationId = ref.watch(ownerStationIdProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('الطلبات'),
        actions: [
          if (stationId != null) const _CustomerChatsButton(),
          const AlertsBellButton(),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: stationId == null
          ? null
          : const AboveFloatingNav(child: _TripFab()),
      body: stationId == null
          ? const _NoStation()
          : const _OrdersList(),
    );
  }
}

/// يفتح رسائل العملاء العامة، مع نقطة حين تنتظر محادثة ردّ المحطة.
class _CustomerChatsButton extends ConsumerWidget {
  const _CustomerChatsButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final waiting = ref.watch(ownerStationChatsProvider.select((a) =>
        (a.value ?? const <StationChat>[]).where((c) => c.awaitingReply).length));
    return IconButton(
      tooltip: 'رسائل العملاء',
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const OwnerChatsScreen()),
      ),
      icon: Badge(
        isLabelVisible: waiting > 0,
        label: Text('$waiting'),
        child: const Icon(Icons.chat_bubble_outline_rounded),
      ),
    );
  }
}

/// زر بدء «جولة توصيل»: يوصّل مندوب واحد عدة طلبات جاهزة معاً بترتيب يدوي.
class _TripFab extends ConsumerWidget {
  const _TripFab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(stationOrdersProvider).value ?? const <Order>[];
    final deviceId = ref.watch(deviceIdProvider);
    // مؤهّلة للجولة: الجاهزة للإرسال أو التي في الطريق فعلاً — عدا ما يوصّله
    // مندوب آخر الآن من جهازه، كي لا تدخل طلباته جولتنا.
    final eligible = orders
        .where((o) =>
            (o.status == OrderStatus.ready ||
                o.status == OrderStatus.onTheWay) &&
            // المسند لمندوب بحسابه يوصّله هو، لا جولة المحطة.
            !o.isAssigned &&
            !o.lockedByOther(deviceId))
        .toList();
    if (eligible.isEmpty) return const SizedBox.shrink();

    return FloatingActionButton.extended(
      backgroundColor: AppColors.navy,
      onPressed: () => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _TripSetupSheet(orders: eligible),
      ),
      icon: const Icon(Icons.route_rounded),
      label: Text('جولة توصيل (${eligible.length})',
          style: const TextStyle(fontWeight: FontWeight.w700)),
    );
  }
}

/// اختيار الطلبات وترتيبها يدوياً قبل بدء الجولة.
class _TripSetupSheet extends StatefulWidget {
  const _TripSetupSheet({required this.orders});
  final List<Order> orders;

  @override
  State<_TripSetupSheet> createState() => _TripSetupSheetState();
}

class _TripSetupSheetState extends State<_TripSetupSheet> {
  late List<Order> _ordered; // الترتيب اليدوي.
  late Set<String> _selected;

  @override
  void initState() {
    super.initState();
    _ordered = [...widget.orders];
    _selected = widget.orders.map((o) => o.id).toSet();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8),
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: AppRadius.sheet,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: AppColors.dotInactive,
                  borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 14, 20, 2),
            child: Text('جولة توصيل مجمّعة',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary)),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Text('اختر الطلبات ورتّبها بالسحب حسب مسارك.',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
          ),
          const SizedBox(height: 10),
          Flexible(
            child: ReorderableListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: _ordered.length,
              // onReorderItem يعطي الموضع الجديد مصحّحاً بعد الإزالة.
              onReorderItem: (oldI, newI) => setState(() {
                final o = _ordered.removeAt(oldI);
                _ordered.insert(newI, o);
              }),
              itemBuilder: (_, i) {
                final o = _ordered[i];
                final on = _selected.contains(o.id);
                return Container(
                  key: ValueKey(o.id),
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: on ? AppColors.water50 : AppColors.surface,
                    borderRadius: AppRadius.control,
                    border: Border.all(
                        color: on ? AppColors.primary : AppColors.border,
                        width: on ? 1.5 : 1),
                  ),
                  child: CheckboxListTile(
                    value: on,
                    shape: const RoundedRectangleBorder(
                        borderRadius: AppRadius.control),
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        _selected.add(o.id);
                      } else {
                        _selected.remove(o.id);
                      }
                    }),
                    title: Text(
                        '${i + 1}. ${o.customerName} · ${o.displayNumber}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(o.addressSummary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12.5, color: AppColors.textSecondary)),
                    secondary: const Icon(Icons.drag_indicator_rounded,
                        color: AppColors.textTertiary),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
                16, 10, 16, 16 + MediaQuery.of(context).padding.bottom),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _selected.isEmpty
                    ? null
                    : () {
                        final ids = [
                          for (final o in _ordered)
                            if (_selected.contains(o.id)) o.id
                        ];
                        Navigator.of(context).pop();
                        Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) =>
                              BatchDeliveryScreen(orderIds: ids),
                        ));
                      },
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text('بدء الجولة (${_selected.length})'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// نطاق تاريخي لتصفية الطلبات المنتهية (الأرشيف) وتخفيف الحمل.
///
/// الحدود بأيام التقويم المحلي كما في لوحة المحطة: اليوم منذ منتصف الليل،
/// و٧/٣٠ يوماً تشمل اليوم الحالي.
enum _Range {
  today('اليوم', 1),
  week('٧ أيام', 7),
  month('٣٠ يومًا', 30),
  all('الكل', null);

  const _Range(this.label, this.days);
  final String label;
  final int? days;

  DateTime? get cutoff {
    final days = this.days;
    if (days == null) return null;
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day - (days - 1));
  }
}

class _OrdersList extends ConsumerStatefulWidget {
  const _OrdersList();

  @override
  ConsumerState<_OrdersList> createState() => _OrdersListState();
}

class _OrdersListState extends ConsumerState<_OrdersList> {
  _Range _range = _Range.month; // نعرض آخر شهر افتراضياً لتخفيف السجلات.

  /// التبويب الذي اختاره صاحب المحطة؛ null = تلقائي (الجديدة إن وُجدت).
  int? _tab;

  @override
  Widget build(BuildContext context) {
    final ordersAsync = ref.watch(stationOrdersProvider);

    return ordersAsync.when(
      loading: () => const SkeletonList(),
      error: (e, _) => AppErrorView(
        error: e,
        title: 'تعذّر تحميل الطلبات',
        onRetry: () => ref.invalidate(stationOrdersProvider),
      ),
      data: (orders) {
        if (orders.isEmpty) return const _EmptyOrders();

        final incoming =
            orders.where((o) => o.status == OrderStatus.pending).toList();
        final active = orders
            .where((o) => o.status != OrderStatus.pending && o.status.isOpen)
            .toList();
        // المنتهية (الأرشيف): تُصفّى بوقت انتهائها (تسليم/إلغاء) لا بوقت
        // إنشائها، فطلب أُنشئ قبل ٣١ يوماً وسُلّم أمس يظهر في «اليوم»/«٧ أيام».
        // ويُستثنى ما حذفه صاحب المحطة من قائمته (يبقى في التقارير والإدارة).
        final hidden = ref.watch(hiddenItemsProvider(kHiddenStationOrders));
        final allDone = orders
            .where((o) => !o.status.isOpen && !hidden.contains(o.id))
            .toList()
          ..sort((a, b) => (b.finishedAt ?? DateTime(0))
              .compareTo(a.finishedAt ?? DateTime(0)));
        final cutoff = _range.cutoff;
        final done = cutoff == null
            ? allDone
            : allDone
                .where((o) =>
                    o.finishedAt != null && !o.finishedAt!.isBefore(cutoff))
                .toList();

        final tab = _tab ??
            (incoming.isNotEmpty
                ? 0
                : active.isNotEmpty
                    ? 1
                    : 2);
        final hiddenCtrl = ref.read(hiddenItemsControllerProvider.notifier);

        return PagedList<Order>(
          resetKey: (tab, _range),
          items: switch (tab) { 0 => incoming, 1 => active, _ => done },
          idOf: (o) => o.id,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          // مساحة سفلية كي لا يغطي زر «جولة التوصيل» آخر بطاقة.
          bottomExtra: 96,
          onRefresh: () async => ref.invalidate(stationOrdersProvider),
          header: [
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SegmentedTabs(
                labels: [
                  incoming.isEmpty ? 'جديدة' : 'جديدة (${incoming.length})',
                  active.isEmpty ? 'جارية' : 'جارية (${active.length})',
                  'الأرشيف',
                ],
                index: tab,
                onChanged: (i) => setState(() => _tab = i),
              ),
            ),
            if (tab == 2) ...[
              _rangeChips(),
              const SizedBox(height: 10),
            ],
          ],
          empty: switch (tab) {
            0 => const _TabEmpty(
                icon: Icons.notifications_none_rounded,
                text: 'لا طلبات جديدة الآن — بنبلّغك فور وصول طلب.',
              ),
            1 => const _TabEmpty(
                icon: Icons.local_shipping_outlined,
                text: 'لا طلبات قيد التجهيز أو التوصيل.',
              ),
            _ => _TabEmpty(
                icon: Icons.inventory_2_outlined,
                text: allDone.isEmpty
                    ? 'لا طلبات منتهية بعد — تظهر هنا بعد تسليمها أو إلغائها.'
                    : 'لا طلبات منتهية في هذه الفترة.',
                // في الأرشيف طلبات أقدم: نعرض الوصول إليها بدل شاشة فارغة.
                actionLabel: allDone.isNotEmpty && _range != _Range.all
                    ? 'عرض الكل (${allDone.length})'
                    : null,
                onAction: () => setState(() => _range = _Range.all),
              ),
          },
          itemBuilder: (_, o) => _OrderCard(order: o),
          // الحذف من الأرشيف فقط: الجديدة والجارية تبقى ظاهرة حتى تنتهي.
          action: tab == 2
              ? ListBulkAction<Order>(
                  run: (items) => hiddenCtrl.hideAll(
                      kHiddenStationOrders, items.map((o) => o.id)),
                  undo: (items) => hiddenCtrl.unhideAll(
                      kHiddenStationOrders, items.map((o) => o.id)),
                  doneMessage: (n) => n == 1
                      ? 'انحذف الطلب من قائمتك'
                      : 'انحذف $n طلبات من قائمتك',
                )
              : null,
        );
      },
    );
  }

  Widget _rangeChips() {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final r in _Range.values)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                label: Text(r.label),
                selected: _range == r,
                onSelected: (_) => setState(() => _range = r),
              ),
            ),
        ],
      ),
    );
  }
}

/// حالة فراغ صغيرة داخل تبويب.
class _TabEmpty extends StatelessWidget {
  const _TabEmpty({
    required this.icon,
    required this.text,
    this.actionLabel,
    this.onAction,
  });
  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              color: AppColors.water50,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 32, color: AppColors.primary),
          ),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textSecondary, height: 1.6),
          ),
          if (actionLabel != null) ...[
            const SizedBox(height: 8),
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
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
    final name = order.customerName.trim().isEmpty ? 'العميل' : order.customerName;
    final date = shortOrderDate(order.createdAt);
    final isNew = order.status == OrderStatus.pending;

    return AppCard(
      padding: const EdgeInsets.all(14),
      // الطلب الجديد مبرَز بإطار سماوي حتى يُرد عليه.
      borderColor: isNew ? AppColors.water200 : null,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => OwnerOrderDetailsScreen(order: order),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppGradients.avatar,
                ),
                alignment: Alignment.center,
                child: Text(
                  name.characters.first,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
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
              OrderStatusBadge(status: order.status),
            ],
          ),
          // تنبيه الطلبات المتأخرة: جديد بلا رد، أو وصل بلا تأكيد.
          _LateHint(order: order),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        order.items
                            .map((i) => '${i.name} ×${i.quantity}')
                            .join('، '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.5,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${order.total.toStringAsFixed(2)} د.أ',
                      style: const TextStyle(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
                if (order.addressSummary.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.place_outlined,
                          size: 15, color: AppColors.textSecondary),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          order.addressSummary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          // أزرار القبول/الرفض تظهر للطلبات الجديدة فقط.
          if (isNew) ...[
            const SizedBox(height: 12),
            _AcceptRejectRow(order: order),
          ],
        ],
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
      showAppSnack(
          context, ok ? done : friendlyError(ref.read(orderActionsProvider).error),
          type: ok ? SnackType.success : SnackType.error);
    }

    final actions = ref.read(orderActionsProvider.notifier);

    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: busy
                ? null
                : () async {
                    final reason = await showCancelReasonSheet(context,
                        title: 'سبب رفض الطلب', confirmLabel: 'رفض الطلب');
                    if (reason == null) return;
                    run(() => actions.reject(order.id, reason: reason),
                        'تم رفض الطلب وأُبلغ العميل بالسبب');
                  },
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
              minimumSize: const Size.fromHeight(46),
              side: BorderSide(
                  color: AppColors.danger.withValues(alpha: 0.4), width: 1.5),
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
              minimumSize: const Size.fromHeight(46),
            ),
            child: const Text('قبول الطلب'),
          ),
        ),
      ],
    );
  }
}

/// منذ متى الطلب في حالته الحالية (من سجل الحالات، أو وقت الإنشاء).
Duration? _timeInStatus(Order o) {
  DateTime? since;
  for (final e in o.statusHistory) {
    if (e.status == o.status && e.at != null) since = e.at;
  }
  since ??= o.createdAt;
  if (since == null) return null;
  return DateTime.now().difference(since);
}

/// يلفت انتباه المحطة لطلب ينتظر رداً منذ مدة، أو وصل ولم يؤكّده العميل.
class _LateHint extends StatelessWidget {
  const _LateHint({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final age = _timeInStatus(order);
    if (age == null) return const SizedBox.shrink();
    final mins = age.inMinutes;
    String? text;
    if (order.status == OrderStatus.pending && mins >= 10) {
      text = 'بانتظار ردّك منذ $mins دقيقة — العميل ينتظر';
    } else if (order.status == OrderStatus.arrived && mins >= 15) {
      text = 'وصل منذ $mins دقيقة ولم يؤكّد العميل — افتح الطلب وأكّد التسليم';
    }
    if (text == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.timer_outlined, size: 16, color: AppColors.warning),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text,
                style: const TextStyle(
                    fontSize: 12.5, height: 1.4, color: AppColors.warningInk)),
          ),
        ],
      ),
    );
  }
}

class _EmptyOrders extends StatelessWidget {
  const _EmptyOrders();

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.inbox_outlined,
      title: 'لا توجد طلبات بعد',
      message: 'ستظهر طلبات العملاء هنا فور وصولها، وبنبلّغك بإشعار.',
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
      showAppSnack(
        context,
        ok
            ? 'تم إنشاء محطتك، صارت ظاهرة للعملاء'
            : 'تعذّر إنشاء المحطة، حاول مجدداً',
        type: ok ? SnackType.success : SnackType.error,
      );
    }

    return EmptyState(
      icon: Icons.storefront_rounded,
      title: 'أنشئ محطتك لاستقبال الطلبات',
      message: 'سننشئ لك محطة بمنتجات مبدئية تقدر تعدّلها، وتظهر مباشرة '
          'للعملاء القريبين.',
      actionLabel: busy ? 'جارٍ الإنشاء...' : 'أنشئ محطتي',
      actionIcon: Icons.add_business_rounded,
      onAction: busy ? null : create,
    );
  }
}
