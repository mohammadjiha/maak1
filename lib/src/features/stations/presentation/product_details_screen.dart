import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../application/cart_providers.dart';
import '../application/station_providers.dart';
import '../domain/product.dart';
import '../domain/order_limits.dart';
import '../../../core/persistence/screen_journal.dart';

class ProductDetailsScreen extends ConsumerStatefulWidget {
  const ProductDetailsScreen({
    super.key,
    required this.product,
    required this.stationId,
    required this.stationName,
  });

  final Product product;
  final String stationId;
  final String stationName;

  @override
  ConsumerState<ProductDetailsScreen> createState() =>
      _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends ConsumerState<ProductDetailsScreen> {
  /// الكمية المختارة للإضافة. تبدأ بأقل كمية للمنتج (والقاعدة معروضة).
  late int _quantity = widget.product.minQuantity;

  @override
  Widget build(BuildContext context) {
    // شاشة قابلة للاستعادة عند فتح التطبيق من جديد (معرّفات فقط).
    return TrackedScreen(
      role: JournalRole.customer,
      screen: ScreenRef(ScreenKind.product, {'station': widget.stationId, 'product': widget.product.id}),
      child: _buildScreen(context),
    );
  }

  Widget _buildScreen(BuildContext context) {
    // نتابع المنتج نفسه في المحطة: تعديل صاحبها للسعر أو الوصف أو الصورة
    // يظهر هنا فوراً، وحذفه أو إخفاؤه يوقف الإضافة للسلة.
    final products =
        ref.watch(stationProductsProvider(widget.stationId)).value;
    final Product? live = products == null
        ? widget.product
        : products.where((p) => p.id == widget.product.id).firstOrNull;
    final product = live ?? widget.product;
    final gone = live == null;
    final station = ref.watch(stationProvider(widget.stationId)).value;
    final stationName = station?.name ?? widget.stationName;
    final closed = station != null && !station.isOpenNow;
    final canAdd = !gone && product.isAvailable && !closed;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        // لا زر مشاركة هنا: كان زراً لا يشارك شيئاً (المشاركة من صفحة المحطة).
        title: const Text('تفاصيل المنتج'),
      ),
      body: ListView(
        padding: EdgeInsets.all(context.pagePadding),
        children: [
          _ProductImage(
            imageUrl: product.imageUrl,
            isAvailable: product.isAvailable,
          ),
          SizedBox(height: context.scale(24)),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: TextStyle(
                        fontSize: context.scale(20),
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.water_drop_outlined,
                          size: 16,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          stationName,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Text(
                '${product.price.toStringAsFixed(2)} د.أ',
                style: TextStyle(
                  fontSize: context.scale(20),
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
          SizedBox(height: context.scale(16)),
          // بلا وصف من المحطة لا نعرض وصفاً مختلَقاً عن المنتج.
          if (product.description.isNotEmpty)
            Text(
              product.description,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
                height: 1.6,
              ),
            ),
          if (productQuantityRule(product).isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              productQuantityRule(product),
              key: const ValueKey('product-quantity-rule'),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryDark,
              ),
            ),
          ],
          if (product.freeShipping) ...[
            const SizedBox(height: 8),
            const Text(
              'توصيل مجاني إن كانت كل أصناف طلبك بتوصيل مجاني',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.successInk,
              ),
            ),
          ],
          SizedBox(height: context.scale(24)),
          Row(
            children: [
              Expanded(
                child: _InfoCard(
                  icon: Icons.verified_outlined,
                  title: 'العلامة التجارية',
                  value: stationName,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _InfoCard(
                  icon: Icons.layers_outlined,
                  title: 'الحجم',
                  // حجم العبوة كما ضبطه صاحب المحطة، وإلا التصنيف.
                  value: product.sizeLabel.isNotEmpty
                      ? product.sizeLabel
                      : product.category.label,
                ),
              ),
            ],
          ),
          SizedBox(height: context.scale(24)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Text(
                  'الكمية',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const Spacer(),
                _QuantitySelector(
                  quantity: _quantity,
                  onChanged: (val) {
                    final cap = product.maxQuantity > 0
                        ? product.maxQuantity
                        : kMaxLineQuantity;
                    if (val > 0 && val <= cap) {
                      setState(() => _quantity = val);
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            context.pagePadding,
            12,
            context.pagePadding,
            12,
          ),
          child: ElevatedButton.icon(
            onPressed: canAdd
                ? () {
                    final currentQty = ref
                        .read(cartProvider(widget.stationId).notifier)
                        .quantityOf(product.id);
                    final target = currentQty + _quantity;
                    if (target < product.minQuantity) {
                      showAppSnack(
                          context,
                          'أقل كمية من «${product.name}» في الطلب '
                          '${product.minQuantity}.',
                          type: SnackType.error);
                      return;
                    }
                    if (product.maxQuantity > 0 &&
                        target > product.maxQuantity) {
                      showAppSnack(context, maxQuantityMessage(product),
                          type: SnackType.error);
                      return;
                    }
                    final added = ref
                        .read(cartProvider(widget.stationId).notifier)
                        .setQuantity(
                          product,
                          currentQty + _quantity,
                        );
                    if (!added) {
                      showAppSnack(context, kMaxOrderLinesMessage,
                          type: SnackType.error);
                      return;
                    }

                    HapticFeedback.selectionClick();
                    showAppSnack(context, 'أُضيف المنتج إلى السلة',
                        type: SnackType.success);
                  }
                : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.navy,
              minimumSize: const Size.fromHeight(56),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.shopping_cart_outlined, size: 22),
            label: Text(
              gone
                  ? 'لم يعد متوفراً'
                  : !product.isAvailable
                      ? 'غير متوفر حالياً'
                      : closed
                          ? 'متاح عند فتح المحطة'
                          : 'إضافة إلى السلة',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductImage extends StatelessWidget {
  const _ProductImage({required this.imageUrl, required this.isAvailable});

  final String imageUrl;
  final bool isAvailable;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: context.scale(240),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F5FA),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Stack(
        children: [
          Center(
            child: imageUrl.isEmpty
                ? const Icon(
                    Icons.water_drop_outlined,
                    size: 80,
                    color: AppColors.primary,
                  )
                : Image.network(imageUrl, fit: BoxFit.contain),
          ),
          if (isAvailable)
            Positioned(
              top: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.cyan.shade50,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'متوفر',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.cyan.shade800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.value,
  });

  final IconData icon;
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.primary, size: 24),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuantitySelector extends StatelessWidget {
  const _QuantitySelector({required this.quantity, required this.onChanged});

  final int quantity;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: () => onChanged(quantity - 1),
            iconSize: 20,
            color: AppColors.primary,
            icon: const Icon(Icons.remove),
          ),
          SizedBox(
            width: 32,
            child: Text(
              '$quantity',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          IconButton(
            onPressed: () => onChanged(quantity + 1),
            iconSize: 20,
            style: IconButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }
}
