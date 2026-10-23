import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_dialogs.dart';
import '../../../core/ui/app_errors.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/ds.dart';
import '../../../core/ui/paged_list.dart';
import '../../../core/ui/skeletons.dart';
import '../application/product_admin_providers.dart';
import '../application/station_owner_providers.dart';
import '../../reports/application/reports_providers.dart';
import '../domain/product.dart';
import '../domain/station.dart';
import 'product_form_screen.dart';
import 'station_info_form_screen.dart';

enum _Filter { all, published, hidden }

/// منتجات المحطة: تصفية (الكل/منشورة/مخفية)، تبديل النشر بلمسة، تعديل وحذف.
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
      appBar: AppBar(
        title: const Text('المنتجات'),
        actions: [
          if (station != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: AppIconButton(
                icon: Icons.storefront_outlined,
                tooltip: 'بيانات المحطة',
                onTap: () => _openStationInfo(station),
              ),
            ),
        ],
      ),
      floatingActionButton: stationId == null
          ? null
          : AboveFloatingNav(
              child: FloatingActionButton.extended(
                onPressed: () => _openForm(),
                icon: const Icon(Icons.add_rounded),
                label: const Text('منتج جديد',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
      body: stationId == null
          ? const _NoStationHint()
          : productsAsync.when(
              loading: () => const SkeletonList(count: 4),
              error: (e, _) => AppErrorView(
                error: e,
                title: 'تعذّر تحميل المنتجات',
                onRetry: () => ref.invalidate(ownerProductsProvider),
              ),
              data: (all) {
                final products = switch (_filter) {
                  _Filter.all => all,
                  _Filter.published => all.where((p) => p.published).toList(),
                  _Filter.hidden => all.where((p) => !p.published).toList(),
                };
                final published = all.where((p) => p.published).length;
                return PagedList<Product>(
                  resetKey: _filter,
                  items: products,
                  idOf: (p) => p.id,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  bottomExtra: 96,
                  header: [
                    if (station != null && !station.isInfoComplete)
                      _IncompleteBanner(onTap: () => _openStationInfo(station)),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SegmentedTabs(
                        labels: [
                          'الكل (${all.length})',
                          'منشورة ($published)',
                          'مخفية (${all.length - published})',
                        ],
                        index: _filter.index,
                        onChanged: (i) =>
                            setState(() => _filter = _Filter.values[i]),
                      ),
                    ),
                  ],
                  empty: _EmptyProducts(
                    filtered: _filter != _Filter.all,
                    onAdd: () => _openForm(),
                  ),
                  itemBuilder: (_, p) => _ProductCard(product: p),
                  action: ListBulkAction<Product>(
                    confirmTitle: (n) =>
                        n == 1 ? 'حذف المنتج؟' : 'حذف $n منتجات؟',
                    confirmMessage: (_) =>
                        'رح ينحذف نهائياً من محطتك ويختفي عن العملاء.',
                    run: (items) async {
                      final ok = await ref
                          .read(productAdminProvider.notifier)
                          .deleteMany(items.map((p) => p.id));
                      if (!ok) throw Exception('delete failed');
                    },
                    doneMessage: (n) =>
                        n == 1 ? 'انحذف المنتج' : 'انحذفت $n منتجات',
                  ),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.warningSoft,
        borderRadius: AppRadius.control,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.control,
          child: const Padding(
            padding: EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: AppColors.warning),
                SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('أكمل بيانات محطتك',
                          style: TextStyle(
                              color: AppColors.warningInk,
                              fontWeight: FontWeight.w700,
                              fontSize: 14)),
                      Text(
                          'لن تظهر محطتك بشكل صحيح للعملاء قبل إكمال البيانات.',
                          style: TextStyle(
                              color: AppColors.warningInk, fontSize: 12.5)),
                    ],
                  ),
                ),
                SizedBox(width: 8),
                Icon(Icons.chevron_left_rounded, color: AppColors.warning),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductCard extends ConsumerWidget {
  const _ProductCard({required this.product});
  final Product product;

  void _edit(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ProductFormScreen(product: product)),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Opacity(
      // المنتج المخفي باهت قليلاً ليتميّز عن المنشور.
      opacity: product.published ? 1 : 0.7,
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        onTap: () => _edit(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WaterThumb(imageUrl: product.imageUrl, size: 64, radius: 14),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(product.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              color: AppColors.textPrimary)),
                      const SizedBox(height: 2),
                      Text(
                        [
                          product.category.label,
                          if (product.sizeLabel.isNotEmpty) product.sizeLabel,
                        ].join(' · '),
                        style: const TextStyle(
                            color: AppColors.textSecondary, fontSize: 12.5),
                      ),
                      const SizedBox(height: 6),
                      Text('${product.price.toStringAsFixed(2)} د.أ',
                          style: const TextStyle(
                              color: AppColors.navy,
                              fontWeight: FontWeight.w700,
                              fontSize: 15)),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'خيارات',
                  icon: const Icon(Icons.more_vert_rounded,
                      color: AppColors.textSecondary),
                  onSelected: (v) {
                    if (v == 'edit') _edit(context);
                    if (v == 'availability') _toggleAvailable(context, ref);
                    if (v == 'delete') _confirmDelete(context, ref);
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Row(children: [
                        Icon(Icons.edit_outlined, size: 19),
                        SizedBox(width: 10),
                        Text('تعديل'),
                      ]),
                    ),
                    // التوفّر يتغيّر يومياً (نفد المخزون/وصل)، فلا يحتاج فتح
                    // نموذج التعديل كاملاً.
                    PopupMenuItem(
                      value: 'availability',
                      child: Row(children: [
                        Icon(
                            product.isAvailable
                                ? Icons.remove_shopping_cart_outlined
                                : Icons.check_circle_outline_rounded,
                            size: 19),
                        const SizedBox(width: 10),
                        Text(product.isAvailable
                            ? 'تعليم كغير متوفر'
                            : 'تعليم كمتوفر'),
                      ]),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(children: [
                        Icon(Icons.delete_outline_rounded,
                            size: 19, color: AppColors.danger),
                        SizedBox(width: 10),
                        Text('حذف',
                            style: TextStyle(color: AppColors.danger)),
                      ]),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                StatusBadge(
                  label: product.isAvailable ? 'متوفر' : 'غير متوفر',
                  tone: product.isAvailable
                      ? BadgeTone.success
                      : BadgeTone.warning,
                  dot: true,
                ),
                if (product.freeShipping)
                  const StatusBadge(
                      label: 'توصيل مجاني',
                      icon: Icons.local_shipping_outlined),
                if (product.floorDeliveryAvailable)
                  const StatusBadge(
                      label: 'للطوابق', icon: Icons.stairs_outlined),
              ],
            ),
            const Divider(height: 20),
            // تبديل النشر: سطر كامل قابل للمس بدل مفتاح صغير.
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _setPublished(context, ref, !product.published),
              child: Row(
                children: [
                  Icon(
                    product.published
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 19,
                    color: product.published
                        ? AppColors.primary
                        : AppColors.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      product.published
                          ? 'منشور — يظهر للعملاء'
                          : 'مخفي — لا يراه العملاء',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: product.published
                            ? AppColors.primaryDark
                            : AppColors.textSecondary,
                      ),
                    ),
                  ),
                  Switch(
                    value: product.published,
                    onChanged: (v) => _setPublished(context, ref, v),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final ok = await confirmAction(
      context,
      title: 'حذف المنتج؟',
      message: 'سيُحذف «${product.name}» نهائياً ولا يمكن التراجع.',
      confirmLabel: 'حذف',
      icon: Icons.delete_outline,
    );
    if (!ok) return;
    final deleted =
        await ref.read(productAdminProvider.notifier).delete(product.id);
    if (!context.mounted) return;
    deleted
        ? showAppSnack(context, 'تم حذف المنتج', type: SnackType.success)
        : showAppSnack(context, 'تعذّر حذف المنتج، حاول مرة أخرى',
            type: SnackType.error);
  }

  Future<void> _setPublished(
      BuildContext context, WidgetRef ref, bool published) async {
    final ok = await ref
        .read(productAdminProvider.notifier)
        .setPublished(product, published);
    if (!ok && context.mounted) {
      showAppSnack(context, 'تعذّر تغيير حالة النشر، حاول مرة أخرى',
          type: SnackType.error);
    }
  }

  Future<void> _toggleAvailable(BuildContext context, WidgetRef ref) async {
    final available = !product.isAvailable;
    final ok = await ref
        .read(productAdminProvider.notifier)
        .save(product.copyWith(isAvailable: available));
    if (!context.mounted) return;
    ok
        ? showAppSnack(
            context,
            available
                ? 'صار «${product.name}» متوفراً'
                : 'صار «${product.name}» غير متوفر — يظهر للعملاء لكن لا يمكن طلبه',
            type: SnackType.success)
        : showAppSnack(context, 'تعذّر تغيير التوفّر، حاول مرة أخرى',
            type: SnackType.error);
  }
}

class _EmptyProducts extends StatelessWidget {
  const _EmptyProducts({required this.filtered, required this.onAdd});
  final bool filtered;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.water_drop_outlined,
      title: filtered ? 'لا منتجات في هذا التصنيف' : 'لا توجد منتجات بعد',
      message: filtered
          ? 'غيّر التصفية لعرض باقي منتجاتك.'
          : 'أضف أول منتج لتبدأ باستقبال الطلبات عليه.',
      actionLabel: filtered ? null : 'إضافة منتج',
      actionIcon: Icons.add_rounded,
      onAction: filtered ? null : onAdd,
    );
  }
}

class _NoStationHint extends StatelessWidget {
  const _NoStationHint();

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.storefront_outlined,
      title: 'أنشئ محطتك أولاً',
      message: 'من تبويب الطلبات اضغط «أنشئ محطتي» لتتمكّن من إضافة المنتجات.',
    );
  }
}
