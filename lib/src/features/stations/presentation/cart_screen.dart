import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../addresses/application/address_providers.dart';
import '../../addresses/domain/address.dart';
import '../../addresses/presentation/address_list_screen.dart';
import '../application/cart_providers.dart';
import '../application/station_providers.dart';
import '../domain/station.dart';

/// مراجعة الطلب قبل تأكيده: تعديل الكميات، حذف الأصناف، واختيار العنوان.
class CartScreen extends ConsumerWidget {
  const CartScreen({super.key, required this.station});

  final Station station;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(stationProvider(station.id)).value ?? station;
    final lines = ref.watch(cartProvider(live.id));
    final subtotal = ref.watch(cartTotalProvider(live.id));
    final address = ref.watch(selectedAddressProvider);

    final gallons = lines
        .where((line) => line.product.category.name == 'gallon')
        .fold<int>(0, (sum, line) => sum + line.quantity);
    final belowMinimum =
        live.minOrderGallons > 0 && gallons < live.minOrderGallons;

    return Scaffold(
      appBar: AppBar(title: const Text('مراجعة الطلب')),
      body: lines.isEmpty
          ? const _EmptyCart()
          : ListView(
              padding: EdgeInsets.fromLTRB(
                context.pagePadding,
                16,
                context.pagePadding,
                24,
              ),
              children: [
                _StationLine(station: live),
                SizedBox(height: context.scale(16)),
                const _SectionTitle('الأصناف'),
                SizedBox(height: context.scale(10)),
                for (final line in lines) ...[
                  _CartLineCard(stationId: live.id, line: line),
                  SizedBox(height: context.scale(10)),
                ],
                SizedBox(height: context.scale(8)),
                const _SectionTitle('عنوان التوصيل'),
                SizedBox(height: context.scale(10)),
                _AddressCard(address: address),
                if (belowMinimum) ...[
                  SizedBox(height: context.scale(14)),
                  _Warning(
                    message: 'أقل طلب من هذه المحطة '
                        '${live.minOrderGallons} جالون، وأضفت $gallons.',
                  ),
                ],
                SizedBox(height: context.scale(20)),
                _Totals(subtotal: subtotal, station: live),
              ],
            ),
      bottomNavigationBar: lines.isEmpty
          ? null
          : _ConfirmBar(
              total: subtotal + live.deliveryFee,
              enabled: !belowMinimum && address != null,
              hint: address == null
                  ? 'اختر عنوان التوصيل أولاً'
                  : belowMinimum
                      ? 'أضف المزيد للوصول للحد الأدنى'
                      : null,
            ),
    );
  }
}

class _StationLine extends StatelessWidget {
  const _StationLine({required this.station});

  final Station station;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.scale(12)),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.storefront_outlined, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              station.name,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          Text(
            '${station.etaMinFrom}-${station.etaMinTo} دقيقة',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// سطر في السلة: تعديل الكمية أو حذف الصنف.
class _CartLineCard extends ConsumerWidget {
  const _CartLineCard({required this.stationId, required this.line});

  final String stationId;
  final CartLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(cartProvider(stationId).notifier);

    return Container(
      padding: EdgeInsets.all(context.scale(12)),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  line.product.name,
                  style: TextStyle(
                    fontSize: context.scale(14),
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => notifier.setQuantity(line.product, 0),
                tooltip: 'حذف الصنف',
                icon: Icon(
                  Icons.delete_outline,
                  size: 20,
                  color: Colors.red.shade400,
                ),
              ),
            ],
          ),
          Row(
            children: [
              Text(
                '${line.product.price.toStringAsFixed(2)} د.أ للحبة',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              const Spacer(),
              _Stepper(
                quantity: line.quantity,
                onChanged: (value) =>
                    notifier.setQuantity(line.product, value),
              ),
              const SizedBox(width: 12),
              Text(
                '${line.total.toStringAsFixed(2)} د.أ',
                style: TextStyle(
                  fontSize: context.scale(14),
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.quantity, required this.onChanged});

  final int quantity;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: quantity <= 1 ? null : () => onChanged(quantity - 1),
            iconSize: 18,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            icon: const Icon(Icons.remove),
          ),
          Text(
            '$quantity',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          IconButton(
            onPressed: () => onChanged(quantity + 1),
            iconSize: 18,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }
}

class _AddressCard extends StatelessWidget {
  const _AddressCard({required this.address});

  final Address? address;

  @override
  Widget build(BuildContext context) {
    void open() => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AddressListScreen()),
        );

    return Container(
      padding: EdgeInsets.all(context.scale(14)),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: address == null ? Colors.red.shade200 : AppColors.border,
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.location_on_outlined,
            color: address == null ? Colors.red.shade400 : AppColors.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: address == null
                ? const Text(
                    'لم تختر عنواناً بعد',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        address!.label,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        address!.summary,
                        style: const TextStyle(
                          fontSize: 11,
                          height: 1.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
          ),
          TextButton(
            onPressed: open,
            child: Text(address == null ? 'اختيار' : 'تغيير'),
          ),
        ],
      ),
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({required this.subtotal, required this.station});

  final double subtotal;
  final Station station;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.scale(14)),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          _Row(label: 'مجموع الأصناف', value: subtotal),
          const SizedBox(height: 8),
          _Row(
            label: 'رسوم التوصيل',
            value: station.deliveryFee,
            freeWhenZero: true,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1),
          ),
          _Row(
            label: 'الإجمالي',
            value: subtotal + station.deliveryFee,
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
  });

  final String label;
  final double value;
  final bool emphasized;
  final bool freeWhenZero;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: emphasized ? context.scale(16) : 13,
      fontWeight: emphasized ? FontWeight.w800 : FontWeight.w500,
      color: emphasized ? AppColors.textPrimary : AppColors.textSecondary,
    );

    return Row(
      children: [
        Text(label, style: style),
        const Spacer(),
        Text(
          freeWhenZero && value == 0
              ? 'مجاني'
              : '${value.toStringAsFixed(2)} د.أ',
          style: style.copyWith(
            color: freeWhenZero && value == 0
                ? Colors.green.shade700
                : style.color,
          ),
        ),
      ],
    );
  }
}

class _Warning extends StatelessWidget {
  const _Warning({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 18, color: Colors.orange.shade800),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12, color: Colors.orange.shade900),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfirmBar extends StatelessWidget {
  const _ConfirmBar({
    required this.total,
    required this.enabled,
    this.hint,
  });

  final double total;
  final bool enabled;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: context.pagePadding,
          vertical: 10,
        ),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hint != null) ...[
              Text(
                hint!,
                style: TextStyle(fontSize: 11, color: Colors.orange.shade800),
              ),
              const SizedBox(height: 6),
            ],
            Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'الإجمالي',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    Text(
                      '${total.toStringAsFixed(2)} د.أ',
                      style: TextStyle(
                        fontSize: context.scale(17),
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: enabled
                        ? () => ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('إرسال الطلب لم يُبنَ بعد.'),
                              ),
                            )
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.navy,
                      minimumSize: const Size.fromHeight(50),
                    ),
                    icon: const Icon(Icons.check_circle_outline, size: 18),
                    label: const Text('تأكيد الطلب'),
                  ),
                ),
              ],
            ),
          ],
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

class _EmptyCart extends StatelessWidget {
  const _EmptyCart();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.shopping_cart_outlined,
            size: 56,
            color: AppColors.dotInactive,
          ),
          SizedBox(height: 14),
          Text('سلتك فارغة'),
        ],
      ),
    );
  }
}
