import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/map/app_map_layers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_dialogs.dart';
import '../../../core/ui/app_errors.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/ds.dart';
import '../../chat/application/chat_providers.dart';
import '../../chat/domain/chat_message.dart';
import '../../reports/application/reports_providers.dart';
import '../application/order_providers.dart';
import '../../drivers/application/driver_providers.dart';
import '../../drivers/presentation/driver_picker_sheet.dart';
import '../domain/order.dart';
import 'chat_screen.dart';
import 'driver_delivery_screen.dart';
import 'widgets/cancel_reason_sheet.dart';
import 'widgets/cash_confirm.dart';
import 'widgets/live_driver_map.dart';
import 'widgets/order_ui.dart';
import '../../../core/persistence/screen_journal.dart';

String _money(double v) => '${v.toStringAsFixed(2)} د.أ';

/// تفاصيل طلب لصاحب المحطة: الحالة والخطوة التالية في الأسفل دائماً،
/// ثم العميل والعنوان والمحتويات والحساب والسجل.
class OwnerOrderDetailsScreen extends ConsumerWidget {
  const OwnerOrderDetailsScreen({super.key, required this.order});

  final Order order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // شاشة قابلة للاستعادة عند فتح التطبيق من جديد (معرّفات فقط).
    return TrackedScreen(
      role: JournalRole.owner,
      screen: ScreenRef(ScreenKind.orderDetails, {'order': order.id}),
      child: _buildScreen(context, ref),
    );
  }

  Widget _buildScreen(BuildContext context, WidgetRef ref) {
    // نتابع الطلب لحظياً من طلبات المحطة حتى ينعكس أي تغيّر فوراً.
    final live = ref.watch(stationOrdersProvider).maybeWhen(
          data: (orders) => orders.firstWhere(
            (o) => o.id == order.id,
            orElse: () => order,
          ),
          orElse: () => order,
        );

    return Scaffold(
      appBar: AppBar(
        title: Column(
          children: [
            const Text('تفاصيل الطلب'),
            Text(
              live.displayNumber,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'نسخ رقم الطلب',
            icon: const Icon(Icons.copy_rounded, size: 20),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: live.displayNumber));
              showAppSnack(context, 'نُسخ رقم الطلب', type: SnackType.success);
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          _StatusCard(order: live),
          // موقع المركبة لحظياً أثناء التوصيل (يختفي خارج «في الطريق/وصل»).
          LiveDriverMap(order: live),
          if (live.status.isOpen && live.status != OrderStatus.pending) ...[
            const SectionHeader(title: 'مندوب التوصيل'),
            _AssignmentCard(order: live),
          ],
          const SectionHeader(title: 'العميل'),
          _CustomerCard(order: live),
          const SizedBox(height: 12),
          _AddressCard(order: live),
          const SectionHeader(title: 'محتويات الطلب'),
          _ItemsCard(order: live),
          const SectionHeader(title: 'الحساب'),
          _BillCard(order: live),
          if (live.statusHistory.isNotEmpty) ...[
            const SectionHeader(title: 'سجل الحالة'),
            _HistoryCard(events: live.statusHistory),
          ],
        ],
      ),
      bottomNavigationBar: _ActionBar(order: live),
    );
  }
}

String _fmtDateTime(DateTime? d) {
  if (d == null) return '—';
  final l = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.year}/${two(l.month)}/${two(l.day)}  ${two(l.hour)}:${two(l.minute)}';
}

// ــــــــــ الإسناد ــــــــــ

/// المندوب المسؤول عن الطلب الآن، وإسناده أو تغييره. تغيير المندوب يقطع
/// وصول السابق للطلب فوراً ويمسح موقعه عند العميل.
class _AssignmentCard extends ConsumerWidget {
  const _AssignmentCard({required this.order});
  final Order order;

  Future<void> _pick(BuildContext context, WidgetRef ref) async {
    final choice = await showDriverPicker(context,
        currentDriverId: order.assignedDriverId);
    if (choice == null || !context.mounted) return;
    if (order.status == OrderStatus.onTheWay && order.isAssigned) {
      final ok = await confirmAction(
        context,
        title: 'المندوب في الطريق',
        message: 'الطلب في الطريق مع ${order.assignedDriverName}. تغيير '
            'المندوب يوقف تتبّعه عند العميل حتى يبدأ المندوب الجديد.',
        confirmLabel: 'تغيير المندوب',
        destructive: false,
      );
      if (!ok || !context.mounted) return;
    }
    final ok = await ref
        .read(driverActionsProvider.notifier)
        .assign(order, choice.driver);
    if (!context.mounted) return;
    final err = ref.read(driverActionsProvider).error;
    showAppSnack(
      context,
      ok
          ? (choice.driver == null
              ? 'أُلغي الإسناد'
              : 'أُسند الطلب إلى ${choice.driver!.name}')
          : '${err ?? 'تعذّر الإسناد'}',
      type: ok ? SnackType.success : SnackType.error,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final assigned = order.isAssigned;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.card,
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(assigned ? Icons.delivery_dining : Icons.person_search,
                  color: assigned ? AppColors.primary : AppColors.textSecondary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  assigned
                      ? order.assignedDriverName.isEmpty
                          ? 'مُسند لمندوب'
                          : order.assignedDriverName
                      : 'غير مُسند — يوصّله حساب المحطة',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(
                onPressed: () => _pick(context, ref),
                child: Text(assigned ? 'تغيير' : 'إسناد'),
              ),
            ],
          ),
          if (order.deliveryIssue.isNotEmpty &&
              order.status == OrderStatus.ready)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: StatusBadge(
                  label: 'تعذّر التوصيل: ${order.deliveryIssue}',
                  tone: BadgeTone.warning,
                  icon: Icons.report_problem_outlined),
            ),
        ],
      ),
    );
  }
}

// ــــــــــ الحالة ــــــــــ

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    if (order.status == OrderStatus.cancelled) {
      final who = order.cancelledByCustomer
          ? 'ألغاه العميل'
          : order.cancelledByAdmin
              ? 'ألغته إدارة غيث'
          : order.cancelledBySystem
              ? 'أُلغي تلقائياً'
              : 'ألغته المحطة';
      final reason = order.cancelReason;
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.dangerSoft,
          borderRadius: AppRadius.card,
        ),
        child: Row(
          children: [
            const Icon(Icons.cancel_outlined, color: AppColors.danger),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                reason == null || reason.isEmpty
                    ? 'أُلغي هذا الطلب ($who)'
                    : 'أُلغي هذا الطلب ($who): $reason',
                style: const TextStyle(
                  color: AppColors.dangerInk,
                  fontWeight: FontWeight.w600,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final date = shortOrderDate(order.createdAt);
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'حالة الطلب',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (date.isNotEmpty)
                Text(
                  date,
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary),
                ),
              const SizedBox(width: 8),
              OrderStatusBadge(status: order.status),
            ],
          ),
          const SizedBox(height: 14),
          _StepRow(current: order.status.stepIndex),
        ],
      ),
    );
  }
}

/// خطوات بأيقونات وأسماء تحتها (أوضح لصاحب المحطة من شريط مجرّد).
class _StepRow extends StatelessWidget {
  const _StepRow({required this.current});
  final int current;

  static const _icons = [
    Icons.receipt_long_rounded,
    Icons.inventory_2_outlined,
    Icons.check_circle_outline_rounded,
    Icons.local_shipping_outlined,
    Icons.home_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < kOrderStepLabels.length; i++)
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 3,
                        color: i == 0
                            ? Colors.transparent
                            : (i <= current
                                ? AppColors.primary
                                : AppColors.water100),
                      ),
                    ),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: i <= current
                            ? AppColors.primary
                            : AppColors.water50,
                        shape: BoxShape.circle,
                        border: i == current
                            ? Border.all(color: AppColors.water200, width: 3)
                            : null,
                      ),
                      child: Icon(
                        i < current ? Icons.check_rounded : _icons[i],
                        size: 15,
                        color: i <= current
                            ? Colors.white
                            : AppColors.textTertiary,
                      ),
                    ),
                    Expanded(
                      child: Container(
                        height: 3,
                        color: i == kOrderStepLabels.length - 1
                            ? Colors.transparent
                            : (i < current
                                ? AppColors.primary
                                : AppColors.water100),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  kOrderStepLabels[i],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.3,
                    color: i <= current
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                    fontWeight:
                        i == current ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// ــــــــــ بطاقة العميل ــــــــــ

class _CustomerCard extends StatelessWidget {
  const _CustomerCard({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final phone = order.addressPhone;
    final name =
        order.customerName.trim().isEmpty ? 'العميل' : order.customerName;

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppGradients.avatar,
            ),
            alignment: Alignment.center,
            child: Text(
              name.characters.first,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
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
                if (phone.isNotEmpty)
                  Text(
                    phone,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                        color: AppColors.textSecondary, fontSize: 13),
                  ),
              ],
            ),
          ),
          _RoundAction(
            icon: Icons.chat_bubble_outline_rounded,
            tooltip: 'مراسلة العميل',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ChatScreen(
                  threadPath: orderThreadPath(order.id),
                  title: name,
                  role: ChatRole.owner,
                  phone: order.addressPhone,
                  trackingOrder: order,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _RoundAction(
            icon: Icons.call_rounded,
            tooltip: 'اتصال بالعميل',
            filled: true,
            onTap: phone.isEmpty ? null : () => _dial(context, phone),
          ),
        ],
      ),
    );
  }

  Future<void> _dial(BuildContext context, String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (context.mounted) {
      showAppSnack(context, 'تعذّر فتح الاتصال على هذا الجهاز.',
          type: SnackType.error);
    }
  }
}

/// زر دائري 46 للدردشة/الاتصال.
class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: !enabled
            ? AppColors.muted
            : filled
                ? AppColors.primary
                : AppColors.water50,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 46,
            height: 46,
            child: Icon(
              icon,
              size: 21,
              color: !enabled
                  ? AppColors.textTertiary
                  : filled
                      ? Colors.white
                      : AppColors.primaryDark,
            ),
          ),
        ),
      ),
    );
  }
}

// ــــــــــ العنوان + الخريطة ــــــــــ

class _AddressCard extends StatelessWidget {
  const _AddressCard({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final hasLocation = order.latitude != null && order.longitude != null;
    final hasFloor = (order.floorNumber ?? '').isNotEmpty;

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.water50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.place_rounded,
                    color: AppColors.primary, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.addressLabel.isEmpty
                          ? 'عنوان التوصيل'
                          : order.addressLabel,
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      order.addressSummary.isEmpty
                          ? order.addressLabel
                          : order.addressSummary,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        height: 1.45,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    // العلامة المميزة تهمّ المندوب أكثر من اسم الشارع أحياناً.
                    if (order.addressLandmark.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.flag_outlined,
                              size: 15, color: AppColors.primaryDark),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              order.addressLandmark,
                              style: const TextStyle(
                                  fontSize: 12.5,
                                  height: 1.45,
                                  color: AppColors.primaryDark),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          // تعليمات العميل تظهر بجانب العنوان لأن المندوب يحتاجها معاً.
          if (hasFloor || order.note.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (hasFloor)
                  StatusBadge(
                    label: 'توصيل للطابق ${order.floorNumber}',
                    tone: BadgeTone.deep,
                    icon: Icons.stairs_outlined,
                  ),
              ],
            ),
            if (order.note.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.warningSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.sticky_note_2_outlined,
                        size: 17, color: AppColors.warning),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        order.note,
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.5,
                          color: AppColors.warningInk,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
          if (hasLocation) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 150,
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: LatLng(order.latitude!, order.longitude!),
                    initialZoom: 15,
                    interactionOptions:
                        const InteractionOptions(flags: InteractiveFlag.none),
                  ),
                  children: [
                    const AppTileLayer(),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: LatLng(order.latitude!, order.longitude!),
                          width: 40,
                          height: 40,
                          child: const Icon(Icons.location_on,
                              color: AppColors.navy, size: 36),
                        ),
                      ],
                    ),
                    const AppMapAttribution(),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ــــــــــ محتويات الطلب ــــــــــ

class _ItemsCard extends StatelessWidget {
  const _ItemsCard({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Column(
        children: [
          for (var i = 0; i < order.items.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Container(
                    constraints: const BoxConstraints(minWidth: 40),
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: AppColors.water50,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '×${order.items[i].quantity}',
                      style: const TextStyle(
                        color: AppColors.primaryDark,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          order.items[i].name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          'سعر الوحدة ${_money(order.items[i].price)}',
                          style: const TextStyle(
                              color: AppColors.textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    _money(order.items[i].total),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppColors.navy,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ــــــــــ ملخص الحساب ــــــــــ

class _BillCard extends StatelessWidget {
  const _BillCard({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          _BillRow(
              label: 'المنتجات (${order.itemCount})',
              value: _money(order.subtotal)),
          const SizedBox(height: 10),
          _BillRow(
            label: 'رسوم التوصيل',
            value:
                order.deliveryFee == 0 ? 'مجاني' : _money(order.deliveryFee),
          ),
          if (order.floorFeeProductId.isNotEmpty) ...[
            const SizedBox(height: 10),
            _BillRow(
              label: 'التوصيل للطابق',
              value: order.floorFee == 0 ? 'مجاني' : _money(order.floorFee),
            ),
          ],
          if (order.discount > 0) ...[
            const SizedBox(height: 10),
            _BillRow(label: 'الخصم', value: '-${_money(order.discount)}'),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1),
          ),
          Row(
            children: [
              const Text(
                'الإجمالي',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                _money(order.total),
                style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.payments_outlined,
                    size: 18, color: AppColors.primary),
                const SizedBox(width: 8),
                const Text(
                  'طريقة الدفع',
                  style:
                      TextStyle(color: AppColors.textSecondary, fontSize: 13),
                ),
                const Spacer(),
                Flexible(
                  child: Text(
                    order.paymentMethod.label,
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
          CashStatus(order: order, by: 'station'),
        ],
      ),
    );
  }
}

class _BillRow extends StatelessWidget {
  const _BillRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    // الاسم في بداية السطر (يمين) والقيمة في نهايته — اتجاه القراءة العربي.
    return Row(
      children: [
        Text(label,
            style: const TextStyle(
                color: AppColors.textSecondary, fontSize: 13.5)),
        const Spacer(),
        Text(value,
            style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600)),
      ],
    );
  }
}

/// سجل حالة الطلب بالتوقيتات — للرجوع للتفاصيل عند أي مشكلة.
class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.events});
  final List<OrderStatusEvent> events;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        children: [
          for (var i = 0; i < events.length; i++)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // خط زمني عمودي بسيط.
                  SizedBox(
                    width: 18,
                    child: Column(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          margin: const EdgeInsets.only(top: 5),
                          decoration: BoxDecoration(
                            color: i == events.length - 1
                                ? AppColors.primary
                                : AppColors.water200,
                            shape: BoxShape.circle,
                          ),
                        ),
                        if (i != events.length - 1)
                          Expanded(
                            child: Container(
                                width: 2, color: AppColors.water100),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        children: [
                          Text(
                            events[i].status.label,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            _fmtDateTime(events[i].at),
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                                color: AppColors.textSecondary, fontSize: 12),
                          ),
                        ],
                      ),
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

// ــــــــــ شريط الإجراءات السفلي ــــــــــ

class _ActionBar extends ConsumerWidget {
  const _ActionBar({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(orderActionsProvider).isLoading;

    Future<void> run(Future<bool> Function() action, String done,
        {VoidCallback? onSuccess}) async {
      final ok = await action();
      if (!context.mounted) return;
      // عند الفشل نعرض السبب: أهمّه أن جهازاً آخر سبقنا وغيّر حالة الطلب.
      showAppSnack(
          context, ok ? done : friendlyError(ref.read(orderActionsProvider).error),
          type: ok ? SnackType.success : SnackType.error);
      if (ok && onSuccess != null) onSuccess();
    }

    final actions = ref.read(orderActionsProvider.notifier);
    const h = Size.fromHeight(52);

    Widget primary(String label, IconData icon,
        Future<bool> Function() onTap, String done,
        {VoidCallback? onSuccess, Color? color}) {
      return ElevatedButton(
        onPressed: busy ? null : () => run(onTap, done, onSuccess: onSuccess),
        style: ElevatedButton.styleFrom(
          minimumSize: h,
          backgroundColor: color,
          // لا نُبهت الزر أثناء التنفيذ كي لا يبدو معطّلاً.
          disabledBackgroundColor: color ?? AppColors.primary,
        ),
        child: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2.4, color: Colors.white))
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 19),
                  const SizedBox(width: 8),
                  Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
                ],
              ),
      );
    }

    Widget finalState(String label, {required bool ok}) => Container(
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: ok ? AppColors.successSoft : AppColors.muted,
            borderRadius: AppRadius.control,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                ok ? Icons.check_circle_rounded : Icons.block_rounded,
                size: 19,
                color: ok ? AppColors.successInk : AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(label,
                  style: TextStyle(
                      color:
                          ok ? AppColors.successInk : AppColors.textSecondary,
                      fontWeight: FontWeight.w600)),
            ],
          ),
        );

    // إلغاء بسبب يراه العميل — متاح في أي مرحلة قبل التسليم.
    Future<void> cancelFlow({String title = 'سبب إلغاء الطلب'}) async {
      final reason = await showCancelReasonSheet(context, title: title);
      if (reason == null) return;
      await run(() => actions.reject(order.id, reason: reason),
          'أُلغي الطلب وأُبلغ العميل بالسبب');
    }

    // تأكيد التسليم من المحطة حين لا يؤكّده العميل.
    Future<void> deliveredFlow() async {
      if (order.paymentMethod == PaymentMethod.cash) {
        final cash = await askCashReceived(context, order);
        if (cash == null) return;
        await run(
            () => actions.markDeliveredByStation(order.id, cashReceived: cash),
            cash
                ? 'سُجّل التسليم واستلام النقد'
                : 'سُجّل التسليم، والنقد بانتظار التأكيد');
        return;
      }
      final sure = await confirmAction(
        context,
        title: 'تأكيد التسليم؟',
        message: 'تأكّد أنك سلّمت الطلب للعميل واستلمت المبلغ. سيُسجَّل '
            'أن المحطة هي من أكّدت التسليم.',
        confirmLabel: 'نعم، تم التسليم',
        cancelLabel: 'تراجع',
        destructive: false,
        icon: Icons.check_circle_outline,
      );
      if (!sure) return;
      await run(() => actions.markDeliveredByStation(order.id),
          'سُجّل الطلب كمُسلَّم');
    }

    Widget cancelButton({String label = 'إلغاء', String? title}) =>
        OutlinedButton(
          onPressed: busy
              ? null
              : () => title == null ? cancelFlow() : cancelFlow(title: title),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.danger,
            minimumSize: h,
            side: BorderSide(
                color: AppColors.danger.withValues(alpha: 0.4), width: 1.5),
          ),
          child: Text(label),
        );

    Widget withCancel(Widget main) => Row(
          children: [
            Expanded(child: cancelButton()),
            const SizedBox(width: 10),
            Expanded(flex: 2, child: main),
          ],
        );

    // طلب مسند لمندوب بحسابه: هو من يُخرجه ويبثّ موقعه. لو أخرجته المحطة
    // من جهازها لبثّت موقعها هي باسم المندوب وحجزت التوصيل عن جهازه. لتوصيله
    // بنفسها تلغي الإسناد أولاً من بطاقة «مندوب التوصيل».
    Widget withDriver(String text) => withCancel(Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.water50,
            borderRadius: AppRadius.control,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.delivery_dining_rounded,
                  size: 19, color: AppColors.primary),
              const SizedBox(width: 8),
              Flexible(
                child: Text(text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ));
    final driverName = order.assignedDriverName.trim().isEmpty
        ? 'المندوب'
        : order.assignedDriverName.trim();

    Widget content;
    switch (order.status) {
      case OrderStatus.ready when order.isAssigned:
        content = withDriver('بانتظار $driverName ليستلمه ويبدأ التوصيل');
        break;
      case OrderStatus.onTheWay when order.isAssigned:
        content = withDriver('في الطريق مع $driverName');
        break;
      case OrderStatus.pending:
        content = withCancel(primary(
            'قبول وبدء التجهيز',
            Icons.check_rounded,
            () => actions.acceptAndPrepare(order.id),
            'تم قبول الطلب وبدء التجهيز'));
        break;
      case OrderStatus.preparing:
        content = withCancel(primary(
            'الطلب جاهز',
            Icons.inventory_2_outlined,
            () => actions.markReady(order.id),
            'الطلب جاهز للتوصيل'));
        break;
      case OrderStatus.ready:
        // بعد الإخراج للتوصيل نفتح شاشة التوصيل مباشرة ليبدأ بثّ الموقع فوراً.
        content = withCancel(primary(
          'إخراج للتوصيل',
          Icons.local_shipping_outlined,
          () => actions.dispatch(order.id),
          'الطلب في الطريق',
          color: AppColors.navy,
          onSuccess: () => Navigator.of(context).push(
            MaterialPageRoute(
                builder: (_) => DriverDeliveryScreen(order: order)),
          ),
        ));
        break;
      case OrderStatus.onTheWay:
        content = withCancel(ElevatedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
                builder: (_) => DriverDeliveryScreen(order: order)),
          ),
          icon: const Icon(Icons.navigation_rounded, size: 19),
          label: const Text('متابعة التوصيل'),
          style: ElevatedButton.styleFrom(
            minimumSize: h,
            backgroundColor: AppColors.navy,
          ),
        ));
        break;
      case OrderStatus.arrived:
        // لا يبقى الطلب عالقاً إن لم يؤكّد العميل: المحطة تؤكّد التسليم بنفسها
        // أو تسجّل أنه لم يتم.
        content = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.water50,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'بانتظار تأكيد العميل. إذا سلّمت الطلب ولم يؤكّد، أكّد التسليم بنفسك.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 12.5, color: AppColors.primaryDark, height: 1.5),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: cancelButton(
                      label: 'لم يتم التسليم',
                      title: 'لماذا لم يتم التسليم؟'),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: busy ? null : deliveredFlow,
                    icon: const Icon(Icons.check_circle_rounded, size: 19),
                    label: const Text('تم التسليم'),
                    style: ElevatedButton.styleFrom(
                      minimumSize: h,
                      backgroundColor: AppColors.successInk,
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
        break;
      case OrderStatus.delivered:
        content = finalState(
            order.deliveredBy == 'station'
                ? 'تم التسليم (بتأكيد المحطة)'
                : 'تم تسليم الطلب',
            ok: true);
        break;
      case OrderStatus.cancelled:
        content = finalState('أُلغي الطلب', ok: false);
        break;
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: AppShadows.lg,
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: content,
      ),
    );
  }
}
