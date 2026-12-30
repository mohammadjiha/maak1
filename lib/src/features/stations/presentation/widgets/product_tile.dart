import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/ds.dart';
import '../../application/cart_providers.dart';
import '../../application/station_providers.dart';
import '../../domain/product.dart';
import '../../domain/order_limits.dart';
import '../product_details_screen.dart';

/// بطاقة منتج: صورة مائية، الاسم والوصف، السعر بالكحلي، ثم زر «+»
/// يتحوّل إلى عدّاد كمية عند الإضافة.
class ProductTile extends ConsumerWidget {
  const ProductTile({
    super.key,
    required this.stationId,
    required this.product,
  });

  final String stationId;
  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lines = ref.watch(cartProvider(stationId));
    final quantity = lines
        .where((line) => line.product.id == product.id)
        .fold<int>(0, (_, line) => line.quantity);
    final notifier = ref.read(cartProvider(stationId).notifier);

    final station = ref.watch(stationProvider(stationId)).value;
    // لا إضافة للسلة والمحطة مغلقة (يوضّح ذلك شريط أعلى الصفحة).
    final closed = station != null && !station.isOpenNow;

    void setQty(int value) {
      // حدود المنتج: الإضافة الأولى بأقل كمية له (القاعدة معروضة تحت
      // السعر)، ولا زيادة فوق أقصاه، و«−» تحت أقلها يحذفه من السلة.
      final next =
          adjustQuantity(product, quantity, value, hardMax: kMaxLineQuantity);
      if (next == null) {
        showAppSnack(context, maxQuantityMessage(product),
            type: SnackType.error);
        return;
      }
      HapticFeedback.selectionClick();
      if (!notifier.setQuantity(product, next)) {
        showAppSnack(context, kMaxOrderLinesMessage, type: SnackType.error);
      }
    }

    return Opacity(
      opacity: product.isAvailable ? 1 : 0.55,
      child: AppCard(
        padding: const EdgeInsets.all(12),
        // إبراز خفيف للمنتج الموجود في السلة.
        borderColor: quantity > 0 ? AppColors.water200 : null,
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ProductDetailsScreen(
                product: product,
                stationId: stationId,
                stationName: station?.name ?? '',
              ),
            ),
          );
        },
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            WaterThumb(imageUrl: product.imageUrl, size: 72),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                      height: 1.35,
                    ),
                  ),
                  // حجم العبوة كما ضبطه صاحب المحطة (كان لا يصل العميل).
                  if (product.sizeLabel.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      product.sizeLabel,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ],
                  if (productQuantityRule(product).isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      productQuantityRule(product),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                  if (product.description.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      product.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                        height: 1.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: product.price.toStringAsFixed(2),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.navy,
                                ),
                              ),
                              const TextSpan(
                                text: ' د.أ',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!product.isAvailable)
                        const StatusBadge(
                            label: 'غير متوفر', tone: BadgeTone.neutral)
                      else if (closed)
                        const Text(
                          'متاح عند فتح المحطة',
                          style: TextStyle(
                              fontSize: 11.5, color: AppColors.textSecondary),
                        )
                      else
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          transitionBuilder: (c, a) =>
                              ScaleTransition(scale: a, child: c),
                          child: quantity == 0
                              ? _AddButton(
                                  key: const ValueKey('add'),
                                  onTap: () => setQty(1),
                                )
                              : _QuantityStepper(
                                  key: const ValueKey('stepper'),
                                  quantity: quantity,
                                  onChanged: setQty,
                                ),
                        ),
                    ],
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

/// زر إضافة مربّع أزرق (بهدف لمس 44).
class _AddButton extends StatelessWidget {
  const _AddButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'إضافة للسلة',
      child: Material(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: const SizedBox(
            width: 44,
            height: 40,
            child: Icon(Icons.add_rounded, color: Colors.white, size: 22),
          ),
        ),
      ),
    );
  }
}

/// عدّاد كمية: خلفية سماوية، ناقص أبيض، زائد أزرق ممتلئ.
class _QuantityStepper extends StatelessWidget {
  const _QuantityStepper({
    super.key,
    required this.quantity,
    required this.onChanged,
  });

  final int quantity;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.water50,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepButton(
            icon: quantity == 1
                ? Icons.delete_outline_rounded
                : Icons.remove_rounded,
            tooltip: quantity == 1 ? 'إزالة' : 'إنقاص',
            onTap: () => onChanged(quantity - 1),
          ),
          SizedBox(
            width: 30,
            child: Text(
              '$quantity',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.navy,
              ),
            ),
          ),
          _StepButton(
            icon: Icons.add_rounded,
            tooltip: 'زيادة',
            filled: true,
            onTap: () => onChanged(quantity + 1),
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: filled ? AppColors.primary : AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 38,
            height: 36,
            child: Icon(
              icon,
              size: 19,
              color: filled ? Colors.white : AppColors.primaryDark,
            ),
          ),
        ),
      ),
    );
  }
}
