import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/prefs/hidden_items.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_dialogs.dart';
import '../../../core/ui/app_snack.dart';
import '../../auth/application/auth_providers.dart';
import '../../moderation/report_service.dart';
import '../../chat/application/chat_providers.dart';
import '../../chat/domain/chat_message.dart';
import '../../orders/presentation/chat_screen.dart';
import 'rate_station_sheet.dart';
import 'station_map_screen.dart';
import '../application/cart_providers.dart';
import '../application/location_providers.dart';
import '../application/station_providers.dart';
import '../application/review_providers.dart';
import '../application/favorites_provider.dart';
import '../domain/product.dart';
import '../domain/station.dart';
import 'cart_screen.dart';
import 'widgets/product_tile.dart';
import 'widgets/station_hero.dart';

/// تفاصيل محطة واحدة: بياناتها ومنتجاتها وتقييماتها.
/// كل ما يظهر هنا مصدره وثيقة المحطة في Firestore، فيختلف من محطة لأخرى
/// بحسب ما يضبطه صاحبها.
class StationDetailScreen extends ConsumerWidget {
  const StationDetailScreen({super.key, required this.initialStation});

  /// النسخة المعروفة وقت الفتح؛ تُستبدل بأول تحديث من الخادم.
  final Station initialStation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // نتابع الوثيقة بدل الاكتفاء بنسخة لحظة الضغط، وإلا بقيت الشاشة
    // تعرض بيانات قديمة بعد أن يعدّلها صاحب المحطة.
    final station =
        ref.watch(stationProvider(initialStation.id)).value ?? initialStation;
    final origin = ref.watch(userLocationProvider);
    final distanceKm = station.distanceKmFrom(origin.lat, origin.lng);
    final productsAsync = ref.watch(stationProductsProvider(station.id));
    final selected = ref.watch(productCategoryProvider(station.id));
    final cartCount = ref.watch(cartCountProvider(station.id));

    return Scaffold(
      appBar: AppBar(
        title: const Text('تفاصيل المحطة'),
        actions: [
          Consumer(
            builder: (context, ref, child) {
              final isFav = ref.watch(favoritesProvider).contains(station.id);
              return IconButton(
                onPressed: () {
                  ref.read(favoritesProvider.notifier).toggleFavorite(station.id);
                },
                tooltip: 'المفضلة',
                icon: Icon(
                  isFav ? Icons.favorite : Icons.favorite_border,
                  color: isFav ? Colors.red : null,
                ),
              );
            },
          ),
          IconButton(
            onPressed: () => _shareStation(context, station),
            tooltip: 'مشاركة',
            icon: const Icon(Icons.share_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.only(bottom: context.scale(24)),
        children: [
          StationHero(station: station),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: context.pagePadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: context.scale(16)),
                _StatsRow(station: station, distanceKm: distanceKm),
                SizedBox(height: context.scale(12)),
                _DeliveryAndHours(station: station),
                SizedBox(height: context.scale(16)),
                _ActionButtons(station: station),
                SizedBox(height: context.scale(24)),
                _SectionTitle(
                  title: 'المنتجات',
                  trailing: productsAsync.value == null
                      ? null
                      : '${productsAsync.value!.length} منتج',
                ),
                SizedBox(height: context.scale(12)),
                _CategoryChips(stationId: station.id, selected: selected),
                SizedBox(height: context.scale(12)),
                productsAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (error, _) => _InlineError(message: '$error'),
                  data: (products) => _Products(
                    stationId: station.id,
                    products: selected == null
                        ? products
                        : products
                            .where((p) => p.category == selected)
                            .toList(),
                  ),
                ),
                SizedBox(height: context.scale(24)),
                const _SectionTitle(title: 'آراء العملاء'),
                SizedBox(height: context.scale(12)),
                _Reviews(stationId: station.id, stationName: station.name),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: cartCount == 0
          ? null
          : _CartBar(station: station),
    );
  }

  /// يشارك بطاقة المحطة: يعرض خيارات المشاركة (واتساب/نسخ) عبر أدوات النظام
  /// المتاحة بلا حِزم إضافية.
  Future<void> _shareStation(BuildContext context, Station station) async {
    final where = [station.region, station.city]
        .where((s) => s.trim().isNotEmpty)
        .join(' - ');
    final mapLink = station.hasLocation
        ? 'https://www.openstreetmap.org/?mlat=${station.latitude}'
            '&mlon=${station.longitude}'
            '#map=16/${station.latitude}/${station.longitude}'
        : '';
    final text = [
      '💧 محطة ${station.name}',
      if (where.isNotEmpty) '📍 $where',
      if (station.phone.isNotEmpty) '📞 ${station.phone}',
      if (mapLink.isNotEmpty) '🗺️ الموقع: $mapLink',
      '',
      'تطبيق غيث — لتوصيل المياه',
    ].join('\n');

    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.chat, color: Color(0xFF25D366)),
              title: const Text('مشاركة عبر واتساب'),
              onTap: () async {
                Navigator.pop(ctx);
                final uri = Uri.parse(
                    'https://wa.me/?text=${Uri.encodeComponent(text)}');
                if (await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy, color: AppColors.primary),
              title: const Text('نسخ التفاصيل'),
              onTap: () {
                Navigator.pop(ctx);
                Clipboard.setData(ClipboardData(text: text));
                showAppSnack(context, 'نُسخت تفاصيل المحطة',
                    type: SnackType.success);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.station, required this.distanceKm});

  final Station station;
  final double distanceKm;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _StatCard(
            icon: Icons.schedule,
            value: '${station.etaMinFrom}-${station.etaMinTo}',
            label: 'دقيقة',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            icon: Icons.route_outlined,
            value: distanceKm.toStringAsFixed(1),
            label: 'كم المسافة',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            icon: Icons.star_rounded,
            iconColor: Colors.amber.shade600,
            value: station.rating.toStringAsFixed(1),
            label: '${station.ratingCount} تقييم',
          ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.value,
    required this.label,
    this.iconColor,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(vertical: context.scale(12)),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Icon(icon, size: 18, color: iconColor ?? AppColors.primary),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: context.scale(15),
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _DeliveryAndHours extends StatelessWidget {
  const _DeliveryAndHours({required this.station});

  final Station station;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _StatCard(
            icon: Icons.local_shipping_outlined,
            value: station.isFreeDelivery
                ? 'مجاني'
                : '${station.deliveryFee.toStringAsFixed(2)} د.أ',
            label: 'رسوم التوصيل',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            icon: Icons.access_time,
            // النطاق يُقرأ من اليسار لليمين، وإلا قلبه RTL فبدا وكأن
            // المحطة تفتح في المساء وتغلق في الصباح.
            value: station.hasWorkingHours
                ? '\u200E${station.opensAt} - ${station.closesAt}'
                : 'غير محدّد',
            label: 'ساعات العمل',
          ),
        ),
      ],
    );
  }
}

class _ActionButtons extends ConsumerWidget {
  const _ActionButtons({required this.station});

  final Station station;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void soon(String what) => showAppSnack(context, '$what لم تُضَف بعد.');

    void openStationChat() {
      final uid = ref.read(authStateProvider).value;
      if (uid == null) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            threadPath: stationThreadPath(station.id, uid),
            title: 'محطة ${station.name}',
            role: ChatRole.customer,
            phone: station.phone,
          ),
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                  builder: (_) => StationMapScreen(station: station)),
            ),
            icon: const Icon(Icons.map_outlined, size: 18),
            label: const Text('عرض على الخريطة'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              side: const BorderSide(color: AppColors.border),
              foregroundColor: AppColors.textPrimary,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: openStationChat,
            icon: const Icon(Icons.chat_bubble_outline, size: 18),
            label: const Text('تحدث مع المحطة'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              side: const BorderSide(color: AppColors.border),
              foregroundColor: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: context.scale(18),
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const Spacer(),
        if (trailing != null)
          Text(
            trailing!,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
      ],
    );
  }
}

class _CategoryChips extends ConsumerWidget {
  const _CategoryChips({required this.stationId, required this.selected});

  final String stationId;
  final ProductCategory? selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(productCategoryProvider(stationId).notifier);

    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _Chip(
            label: 'الكل',
            isSelected: selected == null,
            onTap: () => notifier.select(null),
          ),
          for (final category in ProductCategory.values)
            _Chip(
              label: category.label,
              isSelected: selected == category,
              onTap: () => notifier.select(category),
            ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: isSelected,
        showCheckmark: false,
        onSelected: (_) => onTap(),
        backgroundColor: AppColors.surface,
        selectedColor: AppColors.navy,
        side: BorderSide(
          color: isSelected ? AppColors.navy : AppColors.border,
        ),
        labelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: isSelected ? Colors.white : AppColors.textPrimary,
        ),
      ),
    );
  }
}

class _Products extends StatelessWidget {
  const _Products({required this.stationId, required this.products});

  final String stationId;
  final List<Product> products;

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: context.scale(32)),
        child: const Column(
          children: [
            Icon(Icons.inventory_2_outlined, size: 40, color: AppColors.dotInactive),
            SizedBox(height: 10),
            Text(
              'لم يضف صاحب المحطة منتجات بعد',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        for (final product in products) ...[
          ProductTile(stationId: stationId, product: product),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _Reviews extends ConsumerWidget {
  const _Reviews({required this.stationId, required this.stationName});

  final String stationId;
  final String stationName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviewsAsync = ref.watch(stationReviewsProvider(stationId));
    final canReview = ref.watch(canReviewStationProvider(stationId));

    final addButton = Align(
      alignment: AlignmentDirectional.centerStart,
      child: OutlinedButton.icon(
        onPressed: canReview
            ? () => showRateStationSheet(context,
                stationId: stationId, stationName: stationName)
            : () => showAppSnack(
                context, 'لا يمكنك تقييم المحطة إلا بعد استلام طلب منها.'),
        icon: Icon(canReview ? Icons.star_border : Icons.lock_outline,
            size: 18, color: canReview ? Colors.amber : Colors.grey),
        label: Text(canReview ? 'أضف تقييمك' : 'التقييم بعد استلام طلب'),
        style: OutlinedButton.styleFrom(
          foregroundColor:
              canReview ? AppColors.textPrimary : AppColors.textSecondary,
          side: const BorderSide(color: AppColors.border),
        ),
      ),
    );

    return reviewsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => _InlineError(message: '$error'),
      data: (allReviews) {
        // إخفاء تقييمات الكتّاب المحظورين محلياً.
        final blocked = ref.watch(hiddenItemsProvider('blocked_users'));
        final reviews = allReviews
            .where((r) => r.authorId.isEmpty || !blocked.contains(r.authorId))
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            addButton,
            const SizedBox(height: 12),
            if (reviews.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  'لا توجد تقييمات بعد — كن أول من يقيّم',
                  textAlign: TextAlign.center,
                  style:
                      TextStyle(color: AppColors.textSecondary, fontSize: 13),
                ),
              )
            else
              for (final review in reviews) ...[
                _ReviewCard(review: review),
                const SizedBox(height: 10),
              ],
          ],
        );
      },
    );
  }
}

class _ReviewCard extends ConsumerWidget {
  const _ReviewCard({required this.review});

  final Review review;

  Future<void> _blockAuthor(BuildContext context, WidgetRef ref) async {
    final ok = await confirmAction(
      context,
      title: 'حظر ${review.authorName}؟',
      message: 'لن تظهر لك تقييمات هذا المستخدم بعد الآن.',
      confirmLabel: 'حظر',
      cancelLabel: 'تراجع',
      destructive: true,
      icon: Icons.block,
    );
    if (!ok || review.authorId.isEmpty) return;
    await ref
        .read(hiddenItemsProvider('blocked_users').notifier)
        .hide(review.authorId);
    if (context.mounted) {
      showAppSnack(context, 'تم حظر المستخدم', type: SnackType.success);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final initial = review.authorName.isEmpty ? '؟' : review.authorName[0];

    return Container(
      padding: EdgeInsets.all(context.scale(14)),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.primary,
                backgroundImage: review.authorPhotoUrl.isNotEmpty
                    ? NetworkImage(review.authorPhotoUrl)
                    : null,
                child: review.authorPhotoUrl.isEmpty
                    ? Text(
                        initial,
                        style:
                            const TextStyle(color: Colors.white, fontSize: 13),
                      )
                    : null,
              ),
              const SizedBox(width: 10),
              Text(
                review.authorName,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                review.rating.toStringAsFixed(1),
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(width: 2),
              Icon(Icons.star_rounded, size: 14, color: Colors.amber.shade600),
              // إبلاغ/حظر — متطلّب App Store لمحتوى المستخدمين.
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_horiz,
                    size: 18, color: AppColors.textSecondary),
                padding: EdgeInsets.zero,
                onSelected: (v) {
                  if (v == 'report') {
                    showReportSheet(context, ref,
                        type: ReportType.review,
                        targetId: review.id,
                        targetName: review.authorName);
                  } else if (v == 'block') {
                    _blockAuthor(context, ref);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                      value: 'report',
                      child: Text('الإبلاغ عن التقييم',
                          textAlign: TextAlign.right)),
                  PopupMenuItem(
                      value: 'block',
                      child:
                          Text('حظر الكاتب', textAlign: TextAlign.right)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            review.comment,
            style: const TextStyle(
              fontSize: 13,
              height: 1.7,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _CartBar extends ConsumerWidget {
  const _CartBar({required this.station});

  final Station station;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = ref.watch(cartTotalProvider(station.id));
    final count = ref.watch(cartCountProvider(station.id));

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
        child: Row(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'المجموع',
                  style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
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
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => CartScreen(station: station),
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  minimumSize: const Size.fromHeight(50),
                ),
                icon: const Icon(Icons.shopping_cart_outlined, size: 18),
                label: Text('عرض السلة ($count)'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        children: [
          const Icon(Icons.cloud_off, color: Colors.grey),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
