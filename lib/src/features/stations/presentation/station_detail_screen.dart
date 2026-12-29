import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/paging/fetch_limit.dart';
import '../../../core/prefs/hidden_items.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_dialogs.dart';
import '../../../core/ui/app_errors.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/ds.dart';
import '../../../core/ui/skeletons.dart';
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
import 'my_carts_screen.dart';
import 'widgets/product_tile.dart';
import 'widgets/station_hero.dart';
import 'widgets/station_offline_banner.dart';
import '../../../core/persistence/screen_journal.dart';

/// تفاصيل محطة واحدة: بياناتها ومنتجاتها وتقييماتها.
/// كل ما يظهر هنا مصدره وثيقة المحطة في Firestore، فيختلف من محطة لأخرى
/// بحسب ما يضبطه صاحبها.
class StationDetailScreen extends ConsumerWidget {
  const StationDetailScreen({super.key, required this.initialStation});

  /// النسخة المعروفة وقت الفتح؛ تُستبدل بأول تحديث من الخادم.
  final Station initialStation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // شاشة قابلة للاستعادة عند فتح التطبيق من جديد (معرّفات فقط).
    return TrackedScreen(
      role: JournalRole.customer,
      screen: ScreenRef(ScreenKind.station, {'station': initialStation.id}),
      child: _buildScreen(context, ref),
    );
  }

  Widget _buildScreen(BuildContext context, WidgetRef ref) {
    // نتابع الوثيقة بدل الاكتفاء بنسخة لحظة الضغط، وإلا بقيت الشاشة
    // تعرض بيانات قديمة بعد أن يعدّلها صاحب المحطة.
    final stationAsync = ref.watch(stationProvider(initialStation.id));
    // وصلت نسخة الخادم ولم تعد المحطة متاحة (حُذفت أو أوقفها المشرف أو
    // سُحب توثيقها): لا نُبقي النسخة القديمة معروضة كأنها تستقبل طلبات.
    if (stationAsync.hasValue &&
        (stationAsync.value == null ||
            !isCustomerVisible(stationAsync.value!,
                live: ref.watch(firebaseReadyProvider)))) {
      return const _StationUnavailable();
    }
    final station = stationAsync.value ?? initialStation;
    final offline =
        ref.watch(stationOfflineProvider(initialStation.id)).value ?? false;
    final origin = ref.watch(userLocationProvider);
    final distanceKm = station.distanceKmFrom(origin.lat, origin.lng);
    final productsAsync = ref.watch(stationProductsProvider(station.id));
    final selected = ref.watch(productCategoryProvider(station.id));
    final cartCount = ref.watch(cartCountProvider(station.id));

    final isFav = ref.watch(favoritesProvider).contains(station.id);

    return Scaffold(
      // الرأس المائي يصل إلى أعلى الشاشة؛ الأيقونات فوقه داكنة على زجاج أبيض.
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        // آراء العملاء تُجلب 5 بـ5: عند الاقتراب من آخر الصفحة نطلب الدفعة
        // التالية إن وُجدت.
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.extentAfter < 300) _loadMoreReviews(ref, station.id);
            return false;
          },
          child: ListView(
            padding: EdgeInsets.only(bottom: context.scale(24)),
            children: [
              StationHero(
                station: station,
                distanceKm: distanceKm,
                isFavorite: isFav,
                onBack: () => Navigator.of(context).maybePop(),
                onShare: () => _shareStation(context, station),
                onToggleFavorite: () {
                  HapticFeedback.selectionClick();
                  ref.read(favoritesProvider.notifier).toggleFavorite(station.id);
                },
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: context.pagePadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(height: context.scale(12)),
                    if (offline) ...[
                      const StationOfflineBanner(),
                      SizedBox(height: context.scale(12)),
                    ],
                    // نخبر العميل مبكراً أن المحطة مغلقة، قبل أن يعبّئ السلة.
                    if (!station.isOpenNow) ...[
                      _ClosedBanner(station: station),
                      SizedBox(height: context.scale(12)),
                    ],
                    _ActionButtons(station: station),
                    SizedBox(height: context.scale(20)),
                    SectionHeader(
                      title: 'المنتجات',
                      padding: EdgeInsets.zero,
                      actionLabel: productsAsync.value == null
                          ? null
                          : '${productsAsync.value!.length} منتج',
                    ),
                    SizedBox(height: context.scale(12)),
                    // التصنيفات المعروضة هي الموجودة فعلاً في منتجات المحطة فقط.
                    if (_categoriesOf(productsAsync.value).length > 1) ...[
                      _CategoryChips(
                        stationId: station.id,
                        selected: selected,
                        categories: _categoriesOf(productsAsync.value),
                      ),
                      SizedBox(height: context.scale(12)),
                    ],
                    productsAsync.when(
                      loading: () => const Column(
                        children: [SkeletonCard(), SkeletonCard(), SkeletonCard()],
                      ),
                      error: (error, _) => _InlineError(
                        message: friendlyError(error),
                        onRetry: () =>
                            ref.invalidate(stationProductsProvider(station.id)),
                      ),
                      data: (products) => _Products(
                        stationId: station.id,
                        filtered: selected != null,
                        products: selected == null
                            ? products
                            : products
                                .where((p) => p.category == selected)
                                .toList(),
                      ),
                    ),
                    SizedBox(height: context.scale(12)),
                    const SectionHeader(title: 'آراء العملاء'),
                    _Reviews(stationId: station.id, stationName: station.name),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      // شريط السلة يظهر بحركة انزلاق عند إضافة أول منتج.
      bottomNavigationBar: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        transitionBuilder: (child, anim) => SizeTransition(
          sizeFactor: anim,
          child: child,
        ),
        child: cartCount == 0
            ? const SizedBox.shrink()
            : _CartBar(station: station),
      ),
    );
  }

  /// يطلب 5 آراء إضافية إن كانت الدفعة الحالية مكتملة ولا تحميل جارٍ.
  static void _loadMoreReviews(WidgetRef ref, String stationId) {
    final page = ref.read(stationReviewsPageProvider(stationId));
    if (page.isLoading || !(page.value?.hasMore ?? false)) return;
    ref.read(fetchLimitProvider(reviewsLimitKey(stationId)).notifier).more();
  }

  /// يشارك بطاقة المحطة: يعرض خيارات المشاركة (واتساب/نسخ) عبر أدوات النظام
  /// المتاحة بلا حِزم إضافية.
  Future<void> _shareStation(BuildContext context, Station station) async {
    final where = station.fullAddress;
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

/// المحطة لم تعد متاحة للعملاء (حُذفت أو أُوقفت) والعميل على صفحتها.
class _StationUnavailable extends StatelessWidget {
  const _StationUnavailable();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.storefront_outlined,
                  size: 44, color: AppColors.dotInactive),
              SizedBox(height: 12),
              Text(
                'هذه المحطة لم تعد متاحة للطلب حالياً.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionButtons extends ConsumerWidget {
  const _ActionButtons({required this.station});

  final Station station;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void openStationChat() {
      final uid = ref.read(authStateProvider).value;
      if (uid == null) return;
      // نتذكّر المحادثة لتظهر في تبويب «الرسائل» حتى قبل أي طلب، ونعيد
      // إظهارها إن كان العميل قد أخفاها سابقاً.
      final threads = ref.read(hiddenItemsControllerProvider.notifier);
      threads.hide('opened_station_chats', station.id);
      threads.unhide('messages', station.id);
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

    // أزرار «لونية» هادئة كي لا تنافس زر الطلب الرئيسي.
    final style = FilledButton.styleFrom(
      backgroundColor: AppColors.water50,
      foregroundColor: AppColors.primaryDark,
      minimumSize: const Size.fromHeight(46),
      textStyle: const TextStyle(
        fontFamily: 'IBMPlexSansArabic',
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
      ),
    );

    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                  builder: (_) => StationMapScreen(station: station)),
            ),
            icon: const Icon(Icons.map_outlined, size: 18),
            label: const Text('على الخريطة'),
            style: style,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton.icon(
            onPressed: openStationChat,
            icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
            label: const Text('راسل المحطة'),
            style: style,
          ),
        ),
      ],
    );
  }
}

/// التصنيفات الموجودة فعلاً في منتجات المحطة (بترتيب التعريف).
List<ProductCategory> _categoriesOf(List<Product>? products) {
  if (products == null) return const [];
  final present = {for (final p in products) p.category};
  return [
    for (final c in ProductCategory.values)
      if (present.contains(c)) c,
  ];
}

/// شريط يوضّح أن المحطة مغلقة ومتى تفتح.
class _ClosedBanner extends StatelessWidget {
  const _ClosedBanner({required this.station});

  final Station station;

  @override
  Widget build(BuildContext context) {
    // «من … إلى …» بدل «08:00 - 23:00»: الشرطة بين رقمين في نص عربي تقلب
    // ترتيبهما بصرياً فيبدو الدوام معكوساً.
    final hours = station.closedManually || !station.hasWorkingHours
        ? ''
        : ' — تفتح الساعة ‎${station.opensAt} (الدوام من ‎${station.opensAt} '
            'إلى ‎${station.closesAt})';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: AppRadius.control,
      ),
      child: Row(
        children: [
          const Icon(Icons.schedule_rounded,
              color: AppColors.warning, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'المحطة مغلقة الآن$hours. تقدر تتصفّح المنتجات، والطلب متاح لما تفتح.',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.warningInk,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryChips extends ConsumerWidget {
  const _CategoryChips({
    required this.stationId,
    required this.selected,
    required this.categories,
  });

  final String stationId;
  final ProductCategory? selected;
  final List<ProductCategory> categories;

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
          for (final category in categories)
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
      // الشكل من chipTheme (كحبة: أبيض ← كحلي عند الاختيار).
      child: ChoiceChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (_) => onTap(),
      ),
    );
  }
}

class _Products extends StatelessWidget {
  const _Products({
    required this.stationId,
    required this.products,
    this.filtered = false,
  });

  final String stationId;
  final List<Product> products;

  /// هل القائمة مصفّاة بتصنيف؟ (لرسالة فراغ صحيحة).
  final bool filtered;

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: context.scale(32)),
        child: Column(
          children: [
            const Icon(Icons.inventory_2_outlined,
                size: 40, color: AppColors.dotInactive),
            const SizedBox(height: 10),
            Text(
              filtered
                  ? 'لا توجد منتجات في هذا التصنيف'
                  : 'لم يضف صاحب المحطة منتجات بعد',
              style: const TextStyle(
                  color: AppColors.textSecondary, fontSize: 13),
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
    final reviewsAsync = ref.watch(stationReviewsPageProvider(stationId));
    final canReview = ref.watch(canReviewStationProvider(stationId));

    final addButton = Align(
      alignment: AlignmentDirectional.centerStart,
      child: OutlinedButton.icon(
        onPressed: canReview
            ? () => showRateStationSheet(context,
                stationId: stationId, stationName: stationName)
            : () => showAppSnack(
                context, 'لا يمكنك تقييم المحطة إلا بعد استلام طلب منها.'),
        icon: Icon(
            canReview ? Icons.star_border_rounded : Icons.lock_outline_rounded,
            size: 18,
            color: canReview ? AppColors.star : AppColors.textTertiary),
        label: Text(canReview ? 'أضف تقييمك' : 'التقييم بعد استلام طلب'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 42),
          foregroundColor:
              canReview ? AppColors.textPrimary : AppColors.textSecondary,
          side: const BorderSide(color: AppColors.border),
        ),
      ),
    );

    final page = reviewsAsync.value;
    if (page == null) {
      return reviewsAsync.hasError
          ? _InlineError(
              message: friendlyError(reviewsAsync.error!),
              onRetry: () =>
                  ref.invalidate(stationReviewsPageProvider(stationId)),
            )
          : const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            );
    }
    // إخفاء تقييمات الكتّاب المحظورين محلياً.
    final blocked = ref.watch(hiddenItemsProvider('blocked_users'));
    final reviews = page.items
        .where((r) => r.authorId.isEmpty || !blocked.contains(r.authorId))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        addButton,
        const SizedBox(height: 12),
        if (reviews.isEmpty && !page.hasMore)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text(
              'لا توجد تقييمات بعد — كن أول من يقيّم',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
          )
        else
          for (final review in reviews) ...[
            _ReviewCard(review: review),
            const SizedBox(height: 10),
          ],
        // الدفعة التالية تُجلب تلقائياً عند النزول؛ الزر احتياط للصفحات
        // القصيرة التي لا تحتاج تمريراً.
        if (reviewsAsync.isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else if (page.hasMore)
          Center(
            child: TextButton.icon(
              onPressed: () => ref
                  .read(fetchLimitProvider(reviewsLimitKey(stationId)).notifier)
                  .more(),
              icon: const Icon(Icons.expand_more_rounded),
              label: const Text('عرض المزيد من الآراء'),
            ),
          ),
      ],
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
        .read(hiddenItemsControllerProvider.notifier)
        .hide('blocked_users', review.authorId);
    if (context.mounted) {
      showAppSnack(context, 'تم حظر المستخدم', type: SnackType.success);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final initial = review.authorName.isEmpty ? '؟' : review.authorName[0];

    return AppCard(
      padding: EdgeInsets.fromLTRB(14, 10, 6, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppGradients.avatar,
                  image: review.authorPhotoUrl.isNotEmpty
                      ? DecorationImage(
                          image: ResizeImage(NetworkImage(review.authorPhotoUrl),
                              width: 120),
                          fit: BoxFit.cover,
                        )
                      : null,
                ),
                alignment: Alignment.center,
                child: review.authorPhotoUrl.isEmpty
                    ? Text(
                        initial,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      review.authorName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    _Stars(value: review.rating),
                  ],
                ),
              ),
              // إبلاغ/حظر — متطلّب App Store لمحتوى المستخدمين.
              PopupMenuButton<String>(
                tooltip: 'خيارات',
                icon: const Icon(Icons.more_horiz_rounded,
                    size: 20, color: AppColors.textTertiary),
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
          if (review.comment.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: Text(
                review.comment,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.7,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// خمس نجوم صغيرة تعكس التقييم (مع نصف نجمة).
class _Stars extends StatelessWidget {
  const _Stars({required this.value});
  final double value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            value >= i
                ? Icons.star_rounded
                : (value >= i - 0.5
                    ? Icons.star_half_rounded
                    : Icons.star_outline_rounded),
            size: 14,
            color: AppColors.star,
          ),
      ],
    );
  }
}

/// شريط السلة العائم: كحلي عميق، شارة العدد، المجموع، ثم «عرض السلة».
class _CartBar extends ConsumerWidget {
  const _CartBar({required this.station});

  final Station station;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = ref.watch(cartTotalProvider(station.id));
    final count = ref.watch(cartCountProvider(station.id));

    return SafeArea(
      top: false,
      minimum: EdgeInsets.fromLTRB(
          context.pagePadding, 0, context.pagePadding, 12),
      child: Material(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(18),
        elevation: 0,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => CartScreen(station: station)),
          ),
          child: Container(
            height: 60,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              boxShadow: AppShadows.primaryGlow,
            ),
            child: Row(
              children: [
                Container(
                  constraints: const BoxConstraints(minWidth: 32),
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '$count',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                // سلة هذه المحطة وحدها: اسمها، عدد قطعها ومجموع منتجاتها.
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'سلة ${station.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${cartPiecesLabel(count)} · ${total.toStringAsFixed(2)} د.أ',
                        key: const ValueKey('station-cart-bar-summary'),
                        maxLines: 1,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const Text(
                  'عرض السلة',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 6),
                // يُعكس تلقائياً في RTL فيشير يساراً (للأمام).
                const Icon(Icons.arrow_forward_ios_rounded,
                    color: Colors.white70, size: 14),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        children: [
          const Icon(Icons.cloud_off_rounded, color: AppColors.textTertiary),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
          if (onRetry != null)
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('إعادة المحاولة'),
            ),
        ],
      ),
    );
  }
}
