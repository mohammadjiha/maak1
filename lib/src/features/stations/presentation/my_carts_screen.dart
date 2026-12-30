import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_dialogs.dart';
import '../../../core/ui/ds.dart';
import '../../auth/application/auth_providers.dart';
import '../application/cart_providers.dart';
import '../application/station_providers.dart';
import '../domain/order_limits.dart';
import 'cart_screen.dart';
import 'station_detail_screen.dart';
import '../../../core/persistence/screen_journal.dart';

/// «N منتجات» بعدّ القطع، كما في شريط سلة المحطة وشارة «سلتي».
String cartPiecesLabel(int n) => switch (n) {
      1 => 'منتج واحد',
      2 => 'منتجان',
      >= 3 && <= 10 => '$n منتجات',
      _ => '$n منتج',
    };

String _money(double v) => '${v.toStringAsFixed(2)} د.أ';

/// «سلتي»: كل سلال العميل، سلة لكل محطة في بطاقة مستقلة. لا مجموع موحّد
/// للدفع: كل محطة طلب مستقل بتوصيلها وحدّها الأدنى ودفعها.
class MyCartsScreen extends ConsumerWidget {
  const MyCartsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // شاشة قابلة للاستعادة عند فتح التطبيق من جديد (معرّفات فقط).
    return TrackedScreen(
      role: JournalRole.customer,
      screen: const ScreenRef(ScreenKind.myCarts),
      child: _buildScreen(context, ref),
    );
  }

  Widget _buildScreen(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(cartsOverviewProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('سلتي')),
      body: overview.isEmpty
          ? const _EmptyCarts()
          : ListView(
              padding: EdgeInsets.fromLTRB(
                  context.pagePadding, 4, context.pagePadding, 28),
              children: [
                const _SeparateNotice(),
                for (final id in overview.stationIds) ...[
                  const SizedBox(height: 14),
                  _StationCartCard(key: ValueKey('cart-$id'), stationId: id),
                ],
              ],
            ),
    );
  }
}

class _SeparateNotice extends StatelessWidget {
  const _SeparateNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.water50,
        borderRadius: AppRadius.control,
      ),
      child: const Row(
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: AppColors.primary),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'لكل محطة سلة وطلب مستقل: التوصيل والحد الأدنى والدفع لكل محطة '
              'وحدها، وتطلب من محطة واحدة كل مرة.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: AppColors.navy,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// بطاقة سلة محطة واحدة: أصنافها ومجموع منتجاتها وحالتها وزرّاها.
class _StationCartCard extends ConsumerWidget {
  const _StationCartCard({super.key, required this.stationId});

  final String stationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stationAsync = ref.watch(stationProvider(stationId));
    final cart = ref.watch(liveCartProvider(stationId));
    final live = ref.watch(firebaseReadyProvider);

    final station = stationAsync.value;
    if (stationAsync.isLoading && station == null) {
      return const AppCard(
        child: SizedBox(
          height: 120,
          child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
        ),
      );
    }
    if (station == null || !isCustomerVisible(station, live: live)) {
      return _UnavailableStationCart(stationId: stationId);
    }

    final open = station.isOpenNow;
    // حدود الطلب (لكل منتج وللمحطة) بالقيم الحالية.
    final violations =
        cart.count == 0 ? const <LimitViolation>[] : cart.limitViolations(station);
    final goneCount = cart.lines.where((l) => !l.orderable).length;

    void openCart() => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) =>
            CartScreen(station: station, openedFromStation: false)));

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      onTap: openCart,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              WaterThumb(
                imageUrl:
                    station.logoUrl.isNotEmpty ? station.logoUrl : station.imageUrl,
                size: 46,
                radius: 12,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      station.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      open
                          ? 'مفتوحة الآن · التوصيل ${station.deliveryFee == 0 ? 'مجاني' : _money(station.deliveryFee)}'
                          : 'مغلقة حالياً',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: open ? AppColors.successInk : AppColors.dangerInk,
                      ),
                    ),
                  ],
                ),
              ),
              StatusBadge(
                label: cartPiecesLabel(cart.count),
                tone: BadgeTone.water,
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 8),
          for (final line in cart.lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${line.quantity} × ${line.current.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: line.orderable
                            ? AppColors.textPrimary
                            : AppColors.textTertiary,
                        decoration:
                            line.orderable ? null : TextDecoration.lineThrough,
                      ),
                    ),
                  ),
                  Text(
                    line.orderable ? _money(line.total) : 'غير متوفر',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: line.orderable
                          ? AppColors.textSecondary
                          : AppColors.warningInk,
                    ),
                  ),
                ],
              ),
            ),
          if (cart.hasChanges)
            _Warning(goneCount > 0
                ? 'بعض الأصناف لم تعد متوفرة أو تغيّر سعرها. راجعها في سلة المحطة.'
                : 'غيّرت المحطة بعض الأسعار. المجموع بالأسعار الحالية.'),
          for (final v in violations) _Warning(v.message),
          const SizedBox(height: 10),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'إجمالي المنتجات',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              Text(
                _money(cart.subtotal),
                key: ValueKey('subtotal-$stationId'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
          const Text(
            'رسوم التوصيل تُضاف عند إتمام طلب المحطة.',
            style: TextStyle(fontSize: 11.5, color: AppColors.textTertiary),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 4,
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) =>
                          StationDetailScreen(initialStation: station))),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    shape: const RoundedRectangleBorder(
                        borderRadius: AppRadius.control),
                  ),
                  child: const Text('أضف من المحطة',
                      maxLines: 1, style: TextStyle(fontSize: 13.5)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 5,
                child: ElevatedButton(
                  key: ValueKey('checkout-$stationId'),
                  onPressed: open && cart.count > 0 ? openCart : null,
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    shape: const RoundedRectangleBorder(
                        borderRadius: AppRadius.control),
                  ),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('إتمام طلب المحطة',
                        maxLines: 1, style: TextStyle(fontSize: 14.5)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Warning extends StatelessWidget {
  const _Warning(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          height: 1.45,
          fontWeight: FontWeight.w600,
          color: AppColors.warningInk,
        ),
      ),
    );
  }
}

/// سلة محطة حُذفت أو أُوقفت: لا طلب منها، ويمكن إزالة سلتها وحدها.
class _UnavailableStationCart extends ConsumerWidget {
  const _UnavailableStationCart({required this.stationId});

  final String stationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(cartCountProvider(stationId));
    return AppCard(
      color: AppColors.muted,
      child: Row(
        children: [
          const Icon(Icons.store_mall_directory_outlined,
              color: AppColors.textTertiary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'محطة لم تعد متاحة على غيث (${cartPiecesLabel(count)} في سلتها). '
              'لا يمكن الطلب منها.',
              style: const TextStyle(
                  fontSize: 13, height: 1.5, color: AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () async {
              final ok = await confirmAction(
                context,
                title: 'إزالة هذه السلة؟',
                message: 'تُحذف أصناف هذه المحطة وحدها، وتبقى سلالك الأخرى.',
                confirmLabel: 'إزالة',
              );
              if (!ok) return;
              HapticFeedback.selectionClick();
              ref.read(cartProvider(stationId).notifier).clear();
            },
            child: const Text('إزالة'),
          ),
        ],
      ),
    );
  }
}

class _EmptyCarts extends StatelessWidget {
  const _EmptyCarts();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: const BoxDecoration(
                color: AppColors.water50,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.shopping_basket_outlined,
                  size: 44, color: AppColors.primary),
            ),
            const SizedBox(height: 16),
            const Text(
              'سلتك فارغة',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text(
              'أضف منتجات من أي محطة، وكل محطة تُطلب وحدها.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 18),
            OutlinedButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('تصفّح المحطات'),
            ),
          ],
        ),
      ),
    );
  }
}
