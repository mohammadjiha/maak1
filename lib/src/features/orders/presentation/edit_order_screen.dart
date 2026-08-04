import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../addresses/application/address_providers.dart';
import '../../addresses/presentation/address_list_screen.dart';
import '../../stations/application/station_providers.dart';
import '../../stations/domain/product.dart';
import '../application/order_providers.dart';
import '../domain/order.dart';

class EditOrderScreen extends ConsumerStatefulWidget {
  const EditOrderScreen({super.key, required this.order});

  final Order order;

  @override
  ConsumerState<EditOrderScreen> createState() => _EditOrderScreenState();
}

class _EditOrderScreenState extends ConsumerState<EditOrderScreen> {
  late bool _isFloorDelivery;
  late final TextEditingController _floorController;
  late final TextEditingController _notesController;
  late List<OrderItem> _items;
  late PaymentMethod _selectedPayment;
  bool _addressChanged = false;

  @override
  void initState() {
    super.initState();
    _isFloorDelivery = widget.order.floorNumber != null && widget.order.floorNumber!.isNotEmpty;
    _floorController = TextEditingController(text: widget.order.floorNumber);
    _notesController = TextEditingController(text: widget.order.note);
    _selectedPayment = widget.order.paymentMethod;
    _items = List.from(widget.order.items);
  }

  @override
  void dispose() {
    _floorController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _setQuantity(Product product, int quantity) {
    setState(() {
      final index = _items.indexWhere((i) => i.productId == product.id);
      if (quantity == 0) {
        if (index != -1) _items.removeAt(index);
      } else {
        if (index != -1) {
          _items[index] = OrderItem(
            productId: product.id,
            name: product.name,
            price: product.price,
            quantity: quantity,
          );
        } else {
          _items.add(OrderItem(
            productId: product.id,
            name: product.name,
            price: product.price,
            quantity: quantity,
          ));
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(stationProductsProvider(widget.order.stationId));
    final newAddress = ref.watch(selectedAddressProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('تعديل الطلب'),
      ),
      body: productsAsync.when(
        data: (products) {
          final subtotal = _items.fold<double>(0, (sum, item) => sum + item.total);

          return ListView(
            padding: EdgeInsets.fromLTRB(
              context.pagePadding,
              16,
              context.pagePadding,
              24,
            ),
            children: [
              const _SectionTitle('المنتجات المختارة'),
              SizedBox(height: context.scale(10)),
              for (final item in _items) ...[
                _EditCartLineCard(
                  item: item,
                  product: products.firstWhere(
                    (p) => p.id == item.productId,
                    orElse: () => Product(
                      id: item.productId,
                      name: item.name,
                      description: '',
                      price: item.price,
                      category: ProductCategory.gallon,
                      imageUrl: '',
                      isAvailable: true,
                    ),
                  ),
                  onQuantityChanged: (q) => _setQuantity(
                    products.firstWhere((p) => p.id == item.productId),
                    q,
                  ),
                ),
                SizedBox(height: context.scale(10)),
              ],
              SizedBox(height: context.scale(16)),
              const _SectionTitle('إضافة منتجات أخرى'),
              SizedBox(height: context.scale(10)),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: products.where((p) => !_items.any((i) => i.productId == p.id)).map((product) {
                    return Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: ActionChip(
                        label: Text('${product.name} (+${product.price} د.أ)'),
                        onPressed: () => _setQuantity(product, 1),
                        backgroundColor: AppColors.surface,
                        side: const BorderSide(color: AppColors.border),
                      ),
                    );
                  }).toList(),
                ),
              ),
              SizedBox(height: context.scale(16)),
              const _SectionTitle('تفاصيل التوصيل'),
              SizedBox(height: context.scale(10)),
              _AddressCard(
                order: widget.order,
                newAddress: _addressChanged ? newAddress : null,
                onTap: () {
                  setState(() => _addressChanged = true);
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AddressListScreen()),
                  );
                },
              ),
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
                deliveryFee: widget.order.deliveryFee,
                discount: widget.order.discount,
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('خطأ في تحميل المنتجات: $e')),
      ),
      bottomNavigationBar: _ConfirmBar(
        order: widget.order,
        items: _items,
        newAddress: _addressChanged ? newAddress : null,
        floorNumber: _isFloorDelivery ? _floorController.text : null,
        notes: _notesController.text,
        paymentMethod: _selectedPayment,
      ),
    );
  }
}

class _EditCartLineCard extends StatelessWidget {
  const _EditCartLineCard({
    required this.item,
    required this.product,
    required this.onQuantityChanged,
  });

  final OrderItem item;
  final Product product;
  final ValueChanged<int> onQuantityChanged;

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
            child: product.imageUrl.isEmpty
                ? const Icon(Icons.water_drop_outlined, color: AppColors.primary)
                : ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      product.imageUrl,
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
                            item.name,
                            style: TextStyle(
                              fontSize: context.scale(14),
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            product.category.label,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => onQuantityChanged(0),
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
                      '${item.price.toStringAsFixed(2)} د.أ',
                      style: TextStyle(
                        fontSize: context.scale(14),
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    _Stepper(
                      quantity: item.quantity,
                      onChanged: onQuantityChanged,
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
            onPressed: quantity <= 1 ? null : () => onChanged(quantity - 1),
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
            onPressed: () => onChanged(quantity + 1),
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

class _AddressCard extends StatelessWidget {
  const _AddressCard({
    required this.order,
    this.newAddress,
    required this.onTap,
  });

  final Order order;
  final dynamic newAddress; // using dynamic to avoid importing Address everywhere just for this
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = newAddress?.label ?? order.addressLabel;
    final summary = newAddress?.summary ?? order.addressSummary;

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
                  '$label - $summary',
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
            onPressed: onTap,
            child: const Text('تعديل'),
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

class _Totals extends StatelessWidget {
  const _Totals({
    required this.subtotal,
    required this.deliveryFee,
    required this.discount,
  });

  final double subtotal;
  final double deliveryFee;
  final double discount;

  @override
  Widget build(BuildContext context) {
    final total = subtotal + deliveryFee - discount;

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
            value: deliveryFee,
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

class _ConfirmBar extends ConsumerWidget {
  const _ConfirmBar({
    required this.order,
    required this.items,
    this.newAddress,
    required this.floorNumber,
    required this.notes,
    required this.paymentMethod,
  });

  final Order order;
  final List<OrderItem> items;
  final dynamic newAddress;
  final String? floorNumber;
  final String notes;
  final PaymentMethod paymentMethod;

  Future<void> _submit(BuildContext context, WidgetRef ref) async {
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الطلب فارغ، أضف منتجات قبل الحفظ.')),
      );
      return;
    }

    final updatedOrder = order.copyWith(
      items: items,
      floorNumber: floorNumber,
      note: notes,
      addressLabel: newAddress?.label ?? order.addressLabel,
      addressSummary: newAddress?.summary ?? order.addressSummary,
      addressPhone: newAddress?.phone ?? order.addressPhone,
      latitude: newAddress?.latitude ?? order.latitude,
      longitude: newAddress?.longitude ?? order.longitude,
      paymentMethod: paymentMethod,
    );

    final success = await ref.read(updateOrderProvider.notifier).submit(updatedOrder);

    if (!context.mounted) return;

    if (!success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تعذّر تحديث الطلب: ${ref.read(updateOrderProvider).error}',
          ),
        ),
      );
      return;
    }

    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تحديث الطلب بنجاح.')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isUpdating = ref.watch(updateOrderProvider).isLoading;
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
            ElevatedButton(
              onPressed: !isUpdating ? () => _submit(context, ref) : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                minimumSize: const Size.fromHeight(56),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: isUpdating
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
                          'تحديث الطلب',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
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
