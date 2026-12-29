import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/ds.dart';
import '../application/order_providers.dart';
import '../domain/order.dart';
import 'edit_order_screen.dart';
import 'order_tracking_screen.dart';
import 'widgets/order_ui.dart';
import '../../../core/persistence/screen_journal.dart';

/// تفاصيل طلب واحد كإيصال: الحالة والتقدّم، المنتجات، التوصيل، الدفع، الملخّص.
class OrderDetailsScreen extends ConsumerWidget {
  const OrderDetailsScreen({super.key, required this.order});

  final Order order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // شاشة قابلة للاستعادة عند فتح التطبيق من جديد (معرّفات فقط).
    return TrackedScreen(
      role: JournalRole.customer,
      screen: ScreenRef(ScreenKind.orderDetails, {'order': order.id}),
      child: _buildScreen(context, ref),
    );
  }

  Widget _buildScreen(BuildContext context, WidgetRef ref) {
    // نسخة حيّة: إن قبلت المحطة الطلب أثناء فتح الشاشة يختفي زر «تعديل».
    final order =
        ref.watch(orderStreamProvider(this.order.id)).value ?? this.order;

    return Scaffold(
      appBar: AppBar(
        title: const Text('تفاصيل الطلب'),
        actions: [
          if (order.status == OrderStatus.pending)
            TextButton.icon(
              onPressed: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute(
                  builder: (_) => EditOrderScreen(order: order),
                ),
              ),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('تعديل'),
            ),
          const SizedBox(width: 6),
        ],
      ),
      bottomNavigationBar: order.status.isOpen
          ? SafeArea(
              minimum: EdgeInsets.fromLTRB(
                  context.pagePadding, 8, context.pagePadding, 12),
              child: ElevatedButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => OrderTrackingScreen(order: order))),
                icon: const Icon(Icons.near_me_rounded, size: 19),
                label: const Text('تتبّع الطلب على الخريطة'),
              ),
            )
          : null,
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          context.pagePadding,
          4,
          context.pagePadding,
          24,
        ),
        children: [
          _HeaderCard(order: order),
          const SectionHeader(title: 'المنتجات'),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              children: [
                for (var i = 0; i < order.items.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _ItemRow(item: order.items[i]),
                ],
              ],
            ),
          ),
          const SectionHeader(title: 'التوصيل والدفع'),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                _InfoRow(
                  icon: Icons.place_rounded,
                  title: order.addressLabel,
                  subtitle: order.addressSummary,
                ),
                if (order.addressLandmark.isNotEmpty) ...[
                  const Divider(height: 1),
                  _InfoRow(
                    icon: Icons.flag_outlined,
                    title: 'علامة مميزة',
                    subtitle: order.addressLandmark,
                  ),
                ],
                if (order.addressPhone.isNotEmpty) ...[
                  const Divider(height: 1),
                  _InfoRow(
                    icon: Icons.phone_outlined,
                    title: 'رقم التواصل مع المندوب',
                    subtitle: order.addressPhone,
                  ),
                ],
                if ((order.floorNumber ?? '').isNotEmpty) ...[
                  const Divider(height: 1),
                  _InfoRow(
                    icon: Icons.stairs_outlined,
                    title: 'توصيل للطابق',
                    subtitle: order.floorNumber!,
                  ),
                ],
                if (order.note.isNotEmpty) ...[
                  const Divider(height: 1),
                  _InfoRow(
                    icon: Icons.edit_note_rounded,
                    title: 'ملاحظتك',
                    subtitle: order.note,
                  ),
                ],
                const Divider(height: 1),
                _InfoRow(
                  icon: switch (order.paymentMethod) {
                    PaymentMethod.cash => Icons.payments_outlined,
                    PaymentMethod.pos => Icons.credit_card_rounded,
                    PaymentMethod.wallet =>
                      Icons.account_balance_wallet_outlined,
                    PaymentMethod.online => Icons.credit_card_rounded,
                  },
                  title: 'طريقة الدفع',
                  subtitle: order.paymentMethod.label,
                ),
              ],
            ),
          ),
          const SectionHeader(title: 'الملخّص'),
          _Totals(order: order),
        ],
      ),
    );
  }
}

/// رأس الإيصال: المحطة، الرقم (قابل للنسخ)، الحالة، التقدّم، وسبب الإلغاء.
class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final cancelled = order.status == OrderStatus.cancelled;
    String? extra;
    if (cancelled) {
      final who = order.cancelledByCustomer
          ? 'ألغيته أنت'
          : order.cancelledByAdmin
              ? 'ألغته إدارة غيث'
          : order.cancelledBySystem
              ? 'أُلغي تلقائياً'
              : 'ألغته المحطة';
      final reason =
          (order.cancelReason ?? '').isEmpty ? '' : ': ${order.cancelReason}';
      extra = '$who$reason';
    } else if (order.status == OrderStatus.delivered &&
        order.deliveredBy == 'station') {
      extra = 'أكّدت المحطة التسليم';
    }
    final date = shortOrderDate(order.createdAt);

    return AppCard(
      padding: const EdgeInsets.all(16),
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
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () {
                        Clipboard.setData(
                            ClipboardData(text: order.displayNumber));
                        showAppSnack(context, 'نُسخ رقم الطلب',
                            type: SnackType.success);
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            [order.displayNumber, if (date.isNotEmpty) date]
                                .join(' · '),
                            style: const TextStyle(
                                fontSize: 12, color: AppColors.textSecondary),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.copy_rounded,
                              size: 13, color: AppColors.textTertiary),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              OrderStatusBadge(status: order.status),
            ],
          ),
          if (!cancelled) ...[
            const SizedBox(height: 16),
            OrderProgressBar(status: order.status),
          ],
          if (extra != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: cancelled ? AppColors.dangerSoft : AppColors.successSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    cancelled
                        ? Icons.info_outline_rounded
                        : Icons.check_circle_outline_rounded,
                    size: 17,
                    color: cancelled ? AppColors.danger : AppColors.successInk,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      extra,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.5,
                        color: cancelled
                            ? AppColors.dangerInk
                            : AppColors.successInk,
                      ),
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

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item});

  final OrderItem item;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          const WaterThumb(size: 48, radius: 12),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.price.toStringAsFixed(2)} د.أ × ${item.quantity}',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          Text(
            '${item.total.toStringAsFixed(2)} د.أ',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.water50,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 20, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.45,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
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

class _Totals extends StatelessWidget {
  const _Totals({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          _Row(label: 'المنتجات (${order.itemCount})', value: order.subtotal),
          const SizedBox(height: 10),
          _Row(
            label: 'رسوم التوصيل',
            value: order.deliveryFee,
            freeWhenZero: true,
          ),
          if (order.floorFeeProductId.isNotEmpty) ...[
            const SizedBox(height: 10),
            _Row(
              label: 'التوصيل للطابق',
              value: order.floorFee,
              freeWhenZero: true,
            ),
          ],
          if (order.discount > 0) ...[
            const SizedBox(height: 10),
            _Row(label: 'الخصم', value: order.discount, isDiscount: true),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1),
          ),
          _Row(label: 'الإجمالي', value: order.total, emphasized: true),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.value,
    this.emphasized = false,
    this.freeWhenZero = false,
    this.isDiscount = false,
  });

  final String label;
  final double value;
  final bool emphasized;
  final bool freeWhenZero;
  final bool isDiscount;

  @override
  Widget build(BuildContext context) {
    final isFree = freeWhenZero && value == 0;
    final text = isFree
        ? 'مجاني'
        : isDiscount
            ? '-${value.toStringAsFixed(2)} د.أ'
            : '${value.toStringAsFixed(2)} د.أ';

    return Row(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: emphasized ? 16 : 13.5,
            fontWeight: emphasized ? FontWeight.w700 : FontWeight.w500,
            color: emphasized ? AppColors.textPrimary : AppColors.textSecondary,
          ),
        ),
        const Spacer(),
        Text(
          text,
          style: TextStyle(
            fontSize: emphasized ? 18 : 13.5,
            fontWeight: emphasized ? FontWeight.w700 : FontWeight.w600,
            color: isFree
                ? AppColors.successInk
                : isDiscount
                    ? AppColors.primary
                    : emphasized
                        ? AppColors.navy
                        : AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}
