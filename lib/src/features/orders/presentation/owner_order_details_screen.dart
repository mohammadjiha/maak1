import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/app_dialogs.dart';
import '../../chat/application/chat_providers.dart';
import '../../chat/domain/chat_message.dart';
import '../../reports/application/reports_providers.dart';
import '../application/order_providers.dart';
import '../domain/order.dart';
import 'chat_screen.dart';
import 'driver_delivery_screen.dart';

String _money(double v) => '${v.toStringAsFixed(2)} د.أ';

class OwnerOrderDetailsScreen extends ConsumerWidget {
  const OwnerOrderDetailsScreen({super.key, required this.order});

  final Order order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // نتابع الطلب لحظياً من طلبات المحطة حتى ينعكس أي تغيّر فوراً.
    final live = ref.watch(stationOrdersProvider).maybeWhen(
          data: (orders) => orders.firstWhere(
            (o) => o.id == order.id,
            orElse: () => order,
          ),
          orElse: () => order,
        );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text('تفاصيل الطلب ${live.displayNumber}',
            style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: AppColors.navy)),
        centerTitle: true,
        iconTheme: const IconThemeData(color: AppColors.navy),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _StatusStepper(status: live.status),
          const SizedBox(height: 16),
          if (live.statusHistory.isNotEmpty) ...[
            _HistoryCard(events: live.statusHistory),
            const SizedBox(height: 16),
          ],
          _CustomerCard(order: live),
          const SizedBox(height: 16),
          _AddressCard(order: live),
          const SizedBox(height: 16),
          _ItemsCard(order: live),
          if (live.note.isNotEmpty ||
              (live.floorNumber != null && live.floorNumber!.isNotEmpty)) ...[
            const SizedBox(height: 16),
            _InstructionsCard(order: live),
          ],
          const SizedBox(height: 16),
          _BillCard(order: live),
          const SizedBox(height: 24),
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
  return '${l.year}/${two(l.month)}/${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
}

/// سجل حالة الطلب بالتوقيتات — للرجوع للتفاصيل عند أي مشكلة.
class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.events});
  final List<OrderStatusEvent> events;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _CardTitle('سجل حالة الطلب', icon: Icons.history),
          const SizedBox(height: 12),
          for (final e in events)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(_fmtDateTime(e.at),
                      style: const TextStyle(
                          color: Colors.grey, fontSize: 11)),
                  Row(
                    children: [
                      Text(e.status.label,
                          style: const TextStyle(
                              color: AppColors.navy,
                              fontSize: 12,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(width: 8),
                      const Icon(Icons.check_circle,
                          color: AppColors.primary, size: 14),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ــــــــــ شريط المراحل ــــــــــ

class _StatusStepper extends StatelessWidget {
  const _StatusStepper({required this.status});
  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    if (status == OrderStatus.cancelled) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.red.shade50,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Row(
          children: [
            Icon(Icons.cancel_outlined, color: Colors.red),
            SizedBox(width: 10),
            Text('أُلغي هذا الطلب',
                style: TextStyle(
                    color: Colors.red, fontWeight: FontWeight.bold)),
          ],
        ),
      );
    }

    final current = status.stepIndex;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Row(
            children: [
              for (var i = 0; i < kOrderStepLabels.length; i++) ...[
                _StepNode(done: i <= current, active: i == current),
                if (i != kOrderStepLabels.length - 1)
                  Expanded(
                    child: Container(
                      height: 3,
                      color: i < current
                          ? AppColors.primary
                          : AppColors.dotInactive,
                    ),
                  ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < kOrderStepLabels.length; i++) ...[
                Expanded(
                  child: Text(kOrderStepLabels[i],
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 9,
                        color: i <= current
                            ? AppColors.navy
                            : Colors.grey,
                        fontWeight:
                            i == current ? FontWeight.bold : FontWeight.normal,
                      )),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text('حالة الطلب: ${status.label}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: AppColors.primaryDark,
                    fontWeight: FontWeight.bold,
                    fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

class _StepNode extends StatelessWidget {
  const _StepNode({required this.done, required this.active});
  final bool done;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: active ? 22 : 18,
      height: active ? 22 : 18,
      decoration: BoxDecoration(
        color: done ? AppColors.primary : Colors.white,
        shape: BoxShape.circle,
        border: Border.all(
          color: done ? AppColors.primary : AppColors.dotInactive,
          width: 2,
        ),
      ),
      child: done
          ? const Icon(Icons.check, size: 12, color: Colors.white)
          : null,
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
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDeco(),
      child: Column(
        children: [
          Row(
            children: [
              const CircleAvatar(
                radius: 24,
                backgroundColor: AppColors.background,
                child: Icon(Icons.person, color: AppColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.customerName.isEmpty ? 'العميل' : order.customerName,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: AppColors.navy),
                    ),
                    if (phone.isNotEmpty)
                      Text(phone,
                          style: const TextStyle(
                              color: Colors.grey, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: phone.isEmpty ? null : () => _dial(phone),
                  icon: const Icon(Icons.phone, size: 18),
                  label: const Text('اتصال'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryDark,
                    side: const BorderSide(color: AppColors.primaryDark),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ChatScreen(
                        threadPath: orderThreadPath(order.id),
                        title: order.customerName.isEmpty
                            ? 'العميل'
                            : order.customerName,
                        role: ChatRole.owner,
                        phone: order.addressPhone,
                        trackingOrder: order,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.chat_bubble_outline,
                      size: 18, color: Colors.white),
                  label: const Text('رسالة',
                      style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryDark,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _dial(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }
}

// ــــــــــ العنوان + الخريطة ــــــــــ

class _AddressCard extends StatelessWidget {
  const _AddressCard({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final hasLocation = order.latitude != null && order.longitude != null;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.location_on_outlined, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(order.addressSummary.isEmpty
                        ? order.addressLabel
                        : order.addressSummary,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: AppColors.navy)),
                    if (order.floorNumber != null &&
                        order.floorNumber!.isNotEmpty)
                      Text('الطابق: ${order.floorNumber}',
                          style: const TextStyle(
                              color: Colors.grey, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
          if (hasLocation) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 140,
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter:
                        LatLng(order.latitude!, order.longitude!),
                    initialZoom: 15,
                    interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.none),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://basemaps.cartocdn.com/light_all/{z}/{x}/{y}{r}.png',
                      retinaMode: RetinaMode.isHighDensity(context),
                      userAgentPackageName: 'com.maak.maak',
                    ),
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
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _CardTitle('محتويات الطلب', icon: Icons.water_drop_outlined),
          const SizedBox(height: 12),
          for (final item in order.items) ...[
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text('${item.quantity}x',
                      style: const TextStyle(
                          color: AppColors.primaryDark,
                          fontWeight: FontWeight.bold,
                          fontSize: 12)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.name,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: AppColors.navy)),
                      Text('سعر الوحدة: ${_money(item.price)}',
                          style: const TextStyle(
                              color: Colors.grey, fontSize: 11)),
                    ],
                  ),
                ),
                Text(_money(item.total),
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: AppColors.navy)),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

// ــــــــــ تعليمات خاصة ــــــــــ

class _InstructionsCard extends StatelessWidget {
  const _InstructionsCard({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _CardTitle('تعليمات خاصة', icon: Icons.sticky_note_2_outlined),
          const SizedBox(height: 10),
          if (order.note.isNotEmpty)
            Text(order.note,
                style: const TextStyle(fontSize: 13, color: AppColors.navy)),
          if (order.floorNumber != null && order.floorNumber!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.navy,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('توصيل للطابق ${order.floorNumber}',
                    style: const TextStyle(
                        color: Colors.white, fontSize: 11)),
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
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDeco(),
      child: Column(
        children: [
          const _CardTitle('ملخص الحساب', icon: Icons.receipt_long_outlined),
          const SizedBox(height: 12),
          _BillRow(label: 'المجموع الفرعي', value: _money(order.subtotal)),
          const SizedBox(height: 8),
          _BillRow(
              label: 'رسوم التوصيل',
              value: order.deliveryFee == 0
                  ? 'مجاني'
                  : _money(order.deliveryFee)),
          if (order.discount > 0) ...[
            const SizedBox(height: 8),
            _BillRow(label: 'الخصم', value: '-${_money(order.discount)}'),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(_money(order.total),
                  style: const TextStyle(
                      color: AppColors.primaryDark,
                      fontSize: 18,
                      fontWeight: FontWeight.bold)),
              const Text('الإجمالي',
                  style: TextStyle(
                      color: AppColors.navy,
                      fontSize: 14,
                      fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(order.paymentMethod.label,
                    style: const TextStyle(
                        color: AppColors.navy,
                        fontWeight: FontWeight.bold,
                        fontSize: 12)),
                const Text('طريقة الدفع',
                    style: TextStyle(color: Colors.grey, fontSize: 12)),
              ],
            ),
          ),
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
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(value,
            style: const TextStyle(
                color: AppColors.navy,
                fontSize: 13,
                fontWeight: FontWeight.w600)),
        Text(label,
            style: const TextStyle(color: Colors.grey, fontSize: 13)),
      ],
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
      showAppSnack(context, ok ? done : 'تعذّر تنفيذ العملية، حاول مجدداً',
          type: ok ? SnackType.success : SnackType.error);
      if (ok && onSuccess != null) onSuccess();
    }

    final actions = ref.read(orderActionsProvider.notifier);

    Widget primary(String label, Future<bool> Function() onTap, String done,
        {VoidCallback? onSuccess}) {
      return SizedBox(
        height: 50,
        child: ElevatedButton(
          onPressed: busy ? null : () => run(onTap, done, onSuccess: onSuccess),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.navy,
            elevation: 0,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
          ),
          child: busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
              : Text(label,
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15)),
        ),
      );
    }

    Widget disabled(String label) => Container(
          height: 50,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(label,
              style: const TextStyle(
                  color: Colors.grey, fontWeight: FontWeight.bold)),
        );

    Widget content;
    switch (order.status) {
      case OrderStatus.pending:
        content = Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 50,
                child: OutlinedButton(
                  onPressed: busy
                      ? null
                      : () async {
                          final c = await confirmAction(context,
                              title: 'إلغاء الطلب؟',
                              message: 'سيُلغى الطلب ويُبلَّغ العميل بذلك.',
                              confirmLabel: 'إلغاء الطلب',
                              icon: Icons.block);
                          if (c) {
                            run(() => actions.reject(order.id), 'أُلغي الطلب');
                          }
                        },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red.shade600,
                    side: BorderSide(color: Colors.red.shade300),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('إلغاء الطلب'),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: primary('قبول وبدء التجهيز',
                  () => actions.acceptAndPrepare(order.id), 'تم قبول الطلب وبدء التجهيز'),
            ),
          ],
        );
        break;
      case OrderStatus.preparing:
        content = primary('تحديد الطلب كجاهز',
            () => actions.markReady(order.id), 'الطلب جاهز للتوصيل');
        break;
      case OrderStatus.ready:
        // بعد الإخراج للتوصيل نفتح شاشة التوصيل مباشرة ليبدأ بثّ الموقع فوراً.
        content = primary(
          'إخراج الطلب للتوصيل',
          () => actions.dispatch(order.id),
          'الطلب في الطريق',
          onSuccess: () => Navigator.of(context).push(
            MaterialPageRoute(
                builder: (_) => DriverDeliveryScreen(order: order)),
          ),
        );
        break;
      case OrderStatus.onTheWay:
        content = SizedBox(
          height: 50,
          child: ElevatedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                  builder: (_) => DriverDeliveryScreen(order: order)),
            ),
            icon: const Icon(Icons.navigation, color: Colors.white),
            label: const Text('متابعة التوصيل ومشاركة موقعي',
                style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15)),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.navy,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          ),
        );
        break;
      case OrderStatus.arrived:
        content = disabled('بانتظار تأكيد العميل للاستلام');
        break;
      case OrderStatus.delivered:
        content = disabled('تم تسليم الطلب');
        break;
      case OrderStatus.cancelled:
        content = disabled('أُلغي الطلب');
        break;
    }

    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: content,
    );
  }
}

// ــــــــــ مساعدات ــــــــــ

BoxDecoration _cardDeco() => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.grey.shade200),
    );

class _CardTitle extends StatelessWidget {
  const _CardTitle(this.title, {required this.icon});
  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(title,
            style: const TextStyle(
                color: AppColors.navy,
                fontSize: 14,
                fontWeight: FontWeight.bold)),
        const SizedBox(width: 8),
        Icon(icon, color: AppColors.primary, size: 18),
      ],
    );
  }
}
