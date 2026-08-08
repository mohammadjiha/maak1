import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../application/product_admin_providers.dart';
import '../application/station_owner_providers.dart';
import '../../reports/application/reports_providers.dart';
import '../domain/product.dart';
import '../domain/station.dart';
import 'product_form_screen.dart';
import 'station_info_form_screen.dart';

enum _Filter { all, published, hidden }

class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  _Filter _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    final stationId = ref.watch(ownerStationIdProvider);
    final productsAsync = ref.watch(ownerProductsProvider);
    final station = ref.watch(myStationProvider).value;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('المنتجات',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          if (station != null)
            IconButton(
              tooltip: 'بيانات المحطة',
              icon: const Icon(Icons.storefront_outlined,
                  color: AppColors.navy),
              onPressed: () => _openStationInfo(station),
            ),
        ],
      ),
      floatingActionButton: stationId == null
          ? null
          : FloatingActionButton(
              onPressed: () => _openForm(),
              backgroundColor: AppColors.primary,
              child: const Icon(Icons.add, color: Colors.white),
            ),
      body: stationId == null
          ? const _NoStationHint()
          : productsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('تعذّر تحميل المنتجات\n$e',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.grey)),
                ),
              ),
              data: (all) {
                final products = switch (_filter) {
                  _Filter.all => all,
                  _Filter.published =>
                    all.where((p) => p.published).toList(),
                  _Filter.hidden =>
                    all.where((p) => !p.published).toList(),
                };
                return Column(
                  children: [
                    if (station != null && !station.isInfoComplete)
                      _IncompleteBanner(
                          onTap: () => _openStationInfo(station)),
                    _FilterTabs(
                      filter: _filter,
                      counts: (
                        all: all.length,
                        published: all.where((p) => p.published).length,
                        hidden: all.where((p) => !p.published).length,
                      ),
                      onSelect: (f) => setState(() => _filter = f),
                    ),
                    Expanded(
                      child: products.isEmpty
                          ? const _EmptyProducts()
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                              itemCount: products.length,
                              itemBuilder: (_, i) =>
                                  _ProductCard(product: products[i]),
                            ),
                    ),
                  ],
                );
              },
            ),
    );
  }

  void _openForm([Product? product]) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ProductFormScreen(product: product)),
    );
  }

  void _openStationInfo(Station station) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StationInfoFormScreen(station: station),
      ),
    );
  }
}

/// لافتة تحثّ صاحب المحطة على إكمال بياناته الإلزامية.
class _IncompleteBanner extends StatelessWidget {
  const _IncompleteBanner({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.orange.shade50,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              // في RTL: التحذير على اليمين (البداية)، وسهم الدخول على اليسار.
              Icon(Icons.warning_amber_rounded, color: Colors.orange.shade700),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('أكمل بيانات محطتك',
                        style: TextStyle(
                            color: Colors.orange.shade900,
                            fontWeight: FontWeight.bold,
                            fontSize: 13)),
                    Text('لن تظهر محطتك بشكل صحيح للعملاء قبل إكمال البيانات.',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            color: Colors.orange.shade800, fontSize: 11)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_left, color: Colors.orange.shade700),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterTabs extends StatelessWidget {
  const _FilterTabs({
    required this.filter,
    required this.counts,
    required this.onSelect,
  });

  final _Filter filter;
  final ({int all, int published, int hidden}) counts;
  final ValueChanged<_Filter> onSelect;

  @override
  Widget build(BuildContext context) {
    Widget tab(String label, _Filter value, int count) {
      final selected = value == filter;
      return Expanded(
        child: GestureDetector(
          onTap: () => onSelect(value),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: selected ? AppColors.primary : Colors.transparent,
                  width: 2.5,
                ),
              ),
            ),
            child: Text(
              '$label ($count)',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: selected ? AppColors.primary : Colors.grey,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      color: Colors.white,
      child: Row(
        children: [
          tab('جميع المنتجات', _Filter.all, counts.all),
          tab('منشورة', _Filter.published, counts.published),
          tab('مخفية', _Filter.hidden, counts.hidden),
        ],
      ),
    );
  }
}

class _ProductCard extends ConsumerWidget {
  const _ProductCard({required this.product});
  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // أدوات التعديل والحذف.
              Column(
                children: [
                  _IconAction(
                    icon: Icons.delete_outline,
                    color: Colors.red.shade400,
                    onTap: () => _confirmDelete(context, ref),
                  ),
                  const SizedBox(height: 8),
                  _IconAction(
                    icon: Icons.edit_outlined,
                    color: AppColors.primary,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ProductFormScreen(product: product),
                      ),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(product.name,
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: AppColors.navy)),
                    const SizedBox(height: 4),
                    if (product.sizeLabel.isNotEmpty)
                      Text('الحجم: ${product.sizeLabel}',
                          style: const TextStyle(
                              color: Colors.grey, fontSize: 11)),
                    const SizedBox(height: 4),
                    Text('${product.price.toStringAsFixed(2)} د.أ',
                        style: const TextStyle(
                            color: AppColors.primaryDark,
                            fontWeight: FontWeight.bold,
                            fontSize: 13)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.water_drop_outlined,
                    color: AppColors.primary),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 6,
            runSpacing: 6,
            children: [
              if (product.freeShipping)
                const _Tag('توصيل مجاني', color: Colors.green),
              if (product.floorDeliveryAvailable)
                const _Tag('توصيل للطوابق', color: AppColors.primary),
              _Tag(product.isAvailable ? 'متوفر' : 'غير متوفر',
                  color: product.isAvailable ? Colors.teal : Colors.orange),
            ],
          ),
          const Divider(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Switch(
                    value: product.published,
                    activeColor: AppColors.primary,
                    onChanged: (v) => ref
                        .read(productAdminProvider.notifier)
                        .setPublished(product, v),
                  ),
                  Text(product.published ? 'نشط' : 'مخفي',
                      style: TextStyle(
                          color: product.published
                              ? AppColors.primary
                              : Colors.grey,
                          fontWeight: FontWeight.bold,
                          fontSize: 12)),
                ],
              ),
              Text(product.category.label,
                  style: const TextStyle(color: Colors.grey, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('حذف المنتج؟'),
        content: Text('سيُحذف «${product.name}» نهائياً.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('تراجع')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حذف')),
        ],
      ),
    );
    if (ok ?? false) {
      await ref.read(productAdminProvider.notifier).delete(product.id);
    }
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction(
      {required this.icon, required this.color, required this.onTap});
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: color, size: 18),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label, {required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          style: TextStyle(
              color: color, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }
}

class _EmptyProducts extends StatelessWidget {
  const _EmptyProducts();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.water_drop_outlined, size: 56, color: Colors.grey),
          SizedBox(height: 12),
          Text('لا توجد منتجات هنا',
              style: TextStyle(fontWeight: FontWeight.w700)),
          SizedBox(height: 6),
          Text('أضف منتجاً جديداً بزر +',
              style: TextStyle(fontSize: 12, color: Colors.grey)),
        ],
      ),
    );
  }
}

class _NoStationHint extends StatelessWidget {
  const _NoStationHint();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.storefront_outlined, size: 56, color: Colors.grey),
            SizedBox(height: 12),
            Text('أنشئ محطتك أولاً',
                style: TextStyle(fontWeight: FontWeight.w700)),
            SizedBox(height: 6),
            Text('من تبويب الطلبات اضغط «أنشئ محطتي» لتتمكّن من إضافة المنتجات.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}
