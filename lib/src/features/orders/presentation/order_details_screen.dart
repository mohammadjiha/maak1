import 'package:flutter/material.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../domain/order.dart';
import 'edit_order_screen.dart';

class OrderDetailsScreen extends StatelessWidget {
  const OrderDetailsScreen({super.key, required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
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
              icon: const Icon(Icons.edit, size: 18),
              label: const Text('تعديل'),
              style: TextButton.styleFrom(foregroundColor: AppColors.primary),
            ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          context.pagePadding,
          16,
          context.pagePadding,
          24,
        ),
        children: [
          const _SectionTitle('المنتجات المختارة'),
          SizedBox(height: context.scale(10)),
          for (final item in order.items) ...[
            _OrderItemCard(item: item),
            SizedBox(height: context.scale(10)),
          ],
          SizedBox(height: context.scale(16)),
          const _SectionTitle('تفاصيل التوصيل'),
          SizedBox(height: context.scale(10)),
          _AddressCard(order: order),
          SizedBox(height: context.scale(10)),
          if (order.floorNumber != null && order.floorNumber!.isNotEmpty)
            _DeliveryOptionsCard(floorNumber: order.floorNumber!),
          if (order.note.isNotEmpty) ...[
            SizedBox(height: context.scale(16)),
            const _SectionTitle('ملاحظات الطلب'),
            SizedBox(height: context.scale(10)),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                order.note,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
          SizedBox(height: context.scale(16)),
          const _SectionTitle('طريقة الدفع'),
          SizedBox(height: context.scale(10)),
          _PaymentInfoCard(paymentMethod: order.paymentMethod),
          SizedBox(height: context.scale(20)),
          const _SectionTitle('ملخص الطلب'),
          SizedBox(height: context.scale(10)),
          _Totals(order: order),
        ],
      ),
    );
  }
}

class _OrderItemCard extends StatelessWidget {
  const _OrderItemCard({required this.item});

  final OrderItem item;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.scale(12)),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: context.scale(64),
            height: context.scale(64),
            decoration: BoxDecoration(
              color: AppColors.cardSurface,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.water_drop_outlined, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: TextStyle(
                    fontSize: context.scale(14),
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${item.price.toStringAsFixed(2)} د.أ',
                      style: TextStyle(
                        fontSize: context.scale(14),
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'الكمية: ${item.quantity}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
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

class _AddressCard extends StatelessWidget {
  const _AddressCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.scale(14)),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.location_on_outlined,
            color: AppColors.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'عنوان التوصيل',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${order.addressLabel} - ${order.addressSummary}',
                  style: const TextStyle(
                    fontSize: 13,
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

class _DeliveryOptionsCard extends StatelessWidget {
  const _DeliveryOptionsCard({required this.floorNumber});

  final String floorNumber;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.local_shipping_outlined, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'توصيل للطابق: $floorNumber',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentInfoCard extends StatelessWidget {
  const _PaymentInfoCard({required this.paymentMethod});

  final PaymentMethod paymentMethod;

  @override
  Widget build(BuildContext context) {
    IconData icon;
    switch (paymentMethod) {
      case PaymentMethod.cash:
        icon = Icons.money;
        break;
      case PaymentMethod.pos:
        icon = Icons.point_of_sale;
        break;
      case PaymentMethod.wallet:
        icon = Icons.account_balance_wallet;
        break;
      case PaymentMethod.online:
        icon = Icons.credit_card;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              paymentMethod.label,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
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
    return Container(
      padding: EdgeInsets.all(context.scale(16)),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          _Row(label: 'المنتجات', value: order.subtotal),
          const SizedBox(height: 10),
          _Row(
            label: 'رسوم التوصيل',
            value: order.deliveryFee,
            freeWhenZero: true,
          ),
          const SizedBox(height: 10),
          _Row(
            label: 'الخصم',
            value: order.discount,
            isDiscount: true,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1),
          ),
          _Row(
            label: 'الإجمالي',
            value: order.total,
            emphasized: true,
          ),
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
    final style = TextStyle(
      fontSize: emphasized ? context.scale(16) : 13,
      fontWeight: emphasized ? FontWeight.w800 : FontWeight.w500,
      color: emphasized ? AppColors.textPrimary : AppColors.textSecondary,
    );

    String textValue;
    if (freeWhenZero && value == 0) {
      textValue = 'مجاني';
    } else if (isDiscount && value > 0) {
      textValue = '-${value.toStringAsFixed(2)} د.أ';
    } else {
      textValue = '${value.toStringAsFixed(2)} د.أ';
    }

    Color? color = style.color;
    if (freeWhenZero && value == 0) color = Colors.green.shade700;
    if (isDiscount && value > 0) color = AppColors.primary;
    if (emphasized) color = AppColors.primaryDark;

    return Row(
      children: [
        Text(label, style: style),
        const Spacer(),
        Text(
          textValue,
          style: style.copyWith(color: color),
        ),
      ],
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
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}
