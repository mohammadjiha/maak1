import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../../addresses/application/address_providers.dart';
import '../../addresses/domain/address.dart';
import '../../addresses/presentation/address_list_screen.dart';
import '../../orders/application/order_providers.dart';
import '../../orders/domain/order.dart';
import '../../orders/presentation/order_success_dialog.dart';
import '../application/cart_providers.dart';
import '../application/station_providers.dart';
import '../domain/station.dart';
import '../../home/presentation/customer_shell.dart';

class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key, required this.station});

  final Station station;

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  bool _isFloorDelivery = false;
  PaymentMethod _selectedPayment = PaymentMethod.cash;
  bool _agreedToTerms = false;
  final _floorController = TextEditingController();
  final _notesController = TextEditingController();

  @override
  void dispose() {
    _floorController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final live = ref.watch(stationProvider(widget.station.id)).value ?? widget.station;
    final lines = ref.watch(cartProvider(live.id));
    final subtotal = ref.watch(cartTotalProvider(live.id));
    final address = ref.watch(selectedAddressProvider);

    final belowMinimum = false;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('سلة الطلب'),
      ),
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
                const _SectionTitle('المنتجات المختارة'),
                SizedBox(height: context.scale(10)),
                for (final line in lines) ...[
                  _CartLineCard(stationId: live.id, line: line),
                  SizedBox(height: context.scale(10)),
                ],
                SizedBox(height: context.scale(16)),
                const _SectionTitle('تفاصيل التوصيل'),
                SizedBox(height: context.scale(10)),
                _AddressCard(address: address),
                SizedBox(height: context.scale(10)),
                _DeliveryOptionsCard(
                  isFloorDelivery: _isFloorDelivery,
                  onFloorDeliveryChanged: (val) {
                    setState(() => _isFloorDelivery = val ?? false);
                  },
                  floorController: _floorController,
                ),
                SizedBox(height: context.scale(16)),
                const _SectionTitle('ملاحظات الطلب'),
                SizedBox(height: context.scale(10)),
                TextField(
                  controller: _notesController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'أضف تعليمات خاصة للسائق...',
                    filled: true,
                    fillColor: AppColors.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                  ),
                ),
                SizedBox(height: context.scale(16)),
                const _SectionTitle('طريقة الدفع'),
                SizedBox(height: context.scale(10)),
                _PaymentMethodCard(
                  selectedMethod: _selectedPayment,
                  onChanged: (method) => setState(() => _selectedPayment = method),
                ),
                SizedBox(height: context.scale(20)),
                const _SectionTitle('ملخص الطلب'),
                SizedBox(height: context.scale(10)),
                _Totals(
                  subtotal: subtotal,
                  station: live,
                  discount: 0.0,
                ),
                SizedBox(height: context.scale(16)),
                Row(
                  children: [
                    Checkbox(
                      value: _agreedToTerms,
                      onChanged: (val) => setState(() => _agreedToTerms = val ?? false),
                      activeColor: AppColors.primary,
                    ),
                    const Expanded(
                      child: Text(
                        'أوافق على سياسة الإلغاء والاسترجاع الخاصة بتطبيق Ma\'ak.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
      bottomNavigationBar: lines.isEmpty
          ? null
          : _ConfirmBar(
              station: live,
              address: address,
              total: subtotal + live.deliveryFee, // Discount and floor fee are 0
              enabled: live.isOpen &&
                  !belowMinimum &&
                  address != null &&
                  _agreedToTerms,
              floorNumber: _isFloorDelivery ? _floorController.text : null,
              notes: _notesController.text,
              paymentMethod: _selectedPayment,
              hint: !live.isOpen
                  ? 'المحطة مغلقة حالياً، لا يمكن الطلب'
                  : address == null
                      ? 'اختر عنوان التوصيل أولاً'
                      : !_agreedToTerms
                          ? 'يجب الموافقة على الشروط أولاً'
                          : belowMinimum
                              ? 'أضف المزيد للوصول للحد الأدنى'
                              : null,
            ),
    );
  }
}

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
            child: line.product.imageUrl.isEmpty
                ? const Icon(Icons.water_drop_outlined, color: AppColors.primary)
                : ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      line.product.imageUrl,
                      fit: BoxFit.cover,
                    ),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            line.product.name,
                            style: TextStyle(
                              fontSize: context.scale(14),
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            line.product.category.label,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => notifier.setQuantity(line.product, 0),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      icon: Icon(
                        Icons.delete_outline,
                        size: 20,
                        color: Colors.red.shade400,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${line.product.price.toStringAsFixed(2)} د.أ',
                      style: TextStyle(
                        fontSize: context.scale(14),
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    _Stepper(
                      quantity: line.quantity,
                      onChanged: (value) =>
                          notifier.setQuantity(line.product, value),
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

class _Stepper extends StatelessWidget {
  const _Stepper({required this.quantity, required this.onChanged});

  final int quantity;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: quantity <= 1
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    onChanged(quantity - 1);
                  },
            iconSize: 16,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            icon: const Icon(Icons.remove),
          ),
          Text(
            '$quantity',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: AppColors.textPrimary,
            ),
          ),
          IconButton(
            onPressed: () {
              HapticFeedback.selectionClick();
              onChanged(quantity + 1);
            },
            iconSize: 16,
            padding: EdgeInsets.zero,
            color: AppColors.primary,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }
}

class _DeliveryOptionsCard extends StatelessWidget {
  const _DeliveryOptionsCard({
    required this.isFloorDelivery,
    required this.onFloorDeliveryChanged,
    required this.floorController,
  });

  final bool isFloorDelivery;
  final ValueChanged<bool?> onFloorDeliveryChanged;
  final TextEditingController floorController;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.local_shipping_outlined, color: AppColors.primary),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'خيارات التوصيل',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: isFloorDelivery ? AppColors.primary.withValues(alpha: 0.05) : AppColors.background,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isFloorDelivery ? AppColors.primary : AppColors.border,
              ),
            ),
            child: Row(
              children: [
                Checkbox(
                  value: isFloorDelivery,
                  onChanged: onFloorDeliveryChanged,
                  activeColor: AppColors.primary,
                ),
                const Expanded(
                  child: Text(
                    'توصيل للطوابق',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (isFloorDelivery)
                  Container(
                    width: 100,
                    margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: TextField(
                      controller: floorController,
                      decoration: InputDecoration(
                        hintText: 'رقم الطابق',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        filled: true,
                        fillColor: AppColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      style: const TextStyle(fontSize: 13),
                      keyboardType: TextInputType.text,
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
        crossAxisAlignment: CrossAxisAlignment.start,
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
                        'عنوان التوصيل',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${address!.label} - ${address!.summary}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
          ),
          TextButton(
            onPressed: open,
            child: Text(address == null ? 'اختيار' : 'تعديل'),
          ),
        ],
      ),
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({
    required this.subtotal,
    required this.station,
    required this.discount,
  });

  final double subtotal;
  final Station station;
  final double discount;

  @override
  Widget build(BuildContext context) {
    final total = subtotal + station.deliveryFee - discount;

    return Container(
      padding: EdgeInsets.all(context.scale(16)),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          _Row(label: 'المنتجات', value: subtotal),
          const SizedBox(height: 10),
          _Row(
            label: 'رسوم التوصيل',
            value: station.deliveryFee,
            freeWhenZero: true,
          ),
          const SizedBox(height: 10),
          _Row(
            label: 'الخصم',
            value: discount,
            isDiscount: true,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1),
          ),
          _Row(
            label: 'الإجمالي',
            value: total,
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

class _ConfirmBar extends ConsumerWidget {
  const _ConfirmBar({
    required this.station,
    required this.address,
    required this.total,
    required this.enabled,
    required this.floorNumber,
    required this.notes,
    required this.paymentMethod,
    this.hint,
  });

  final Station station;
  final Address? address;
  final double total;
  final bool enabled;
  final String? floorNumber;
  final String notes;
  final PaymentMethod paymentMethod;
  final String? hint;

  Future<void> _submit(BuildContext context, WidgetRef ref) async {
    final order = await ref.read(placeOrderProvider.notifier).submit(
          station: station,
          address: address!,
          floorNumber: floorNumber,
          note: notes,
          discount: 0.0,
          paymentMethod: paymentMethod,
        );

    if (!context.mounted) return;

    if (order == null) {
      showAppSnack(
        context,
        'تعذّر إرسال الطلب: ${ref.read(placeOrderProvider).error}',
        type: SnackType.error,
      );
      return;
    }

    HapticFeedback.mediumImpact();
    OrderSuccessDialog.show(context, order: order);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSending = ref.watch(placeOrderProvider).isLoading;
    return SafeArea(
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: context.pagePadding,
          vertical: 12,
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
            ElevatedButton(
              onPressed: enabled && !isSending ? () => _submit(context, ref) : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                minimumSize: const Size.fromHeight(56),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: isSending
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'تأكيد الطلب',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(width: 8),
                        // في RTL «للأمام» يشير لليسار.
                        Icon(Icons.arrow_back_ios, size: 16),
                      ],
                    ),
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
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: AppColors.textSecondary,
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

class _PaymentMethodCard extends StatelessWidget {
  const _PaymentMethodCard({
    required this.selectedMethod,
    required this.onChanged,
  });

  final PaymentMethod selectedMethod;
  final ValueChanged<PaymentMethod> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _MethodTile(
          method: PaymentMethod.cash,
          selected: selectedMethod == PaymentMethod.cash,
          icon: Icons.money,
          onTap: () => onChanged(PaymentMethod.cash),
        ),
        const SizedBox(height: 8),
        _MethodTile(
          method: PaymentMethod.pos,
          selected: selectedMethod == PaymentMethod.pos,
          icon: Icons.point_of_sale,
          onTap: () => onChanged(PaymentMethod.pos),
        ),
        const SizedBox(height: 8),
        _MethodTile(
          method: PaymentMethod.wallet,
          selected: selectedMethod == PaymentMethod.wallet,
          icon: Icons.account_balance_wallet,
          onTap: () {},
          disabled: true,
          badge: 'قريباً',
        ),
        const SizedBox(height: 8),
        _MethodTile(
          method: PaymentMethod.online,
          selected: selectedMethod == PaymentMethod.online,
          icon: Icons.credit_card,
          onTap: () {},
          disabled: true,
        ),
      ],
    );
  }
}

class _MethodTile extends StatelessWidget {
  const _MethodTile({
    required this.method,
    required this.selected,
    required this.icon,
    required this.onTap,
    this.disabled = false,
    this.badge,
  });

  final PaymentMethod method;
  final bool selected;
  final IconData icon;
  final VoidCallback onTap;
  final bool disabled;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: disabled ? null : onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.05)
              : (disabled ? Colors.grey.shade100 : AppColors.surface),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
              color: disabled
                  ? Colors.grey.shade400
                  : (selected ? AppColors.primary : Colors.grey.shade400),
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                method.label,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: disabled ? Colors.grey.shade500 : AppColors.textPrimary,
                ),
              ),
            ),
            if (badge != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.blue.shade100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  badge!,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Colors.blue.shade800,
                  ),
                ),
              ),
            const SizedBox(width: 8),
            Icon(
              icon,
              color: disabled ? Colors.grey.shade400 : AppColors.textSecondary,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

