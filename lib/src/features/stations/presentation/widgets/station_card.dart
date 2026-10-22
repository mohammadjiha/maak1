import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/ds.dart';
import '../../application/favorites_provider.dart';
import '../../domain/station.dart';

/// بطاقة محطة: صورة مائية، الاسم والتوثيق، المسافة والوقت، ثم شارات
/// التقييم والحالة والتوصيل — مرتّبة بحسب ما يقرّر به العميل أولاً.
class StationCard extends ConsumerWidget {
  const StationCard({
    super.key,
    required this.station,
    required this.distanceKm,
    this.onTap,
  });

  final Station station;
  final double distanceKm;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isFav = ref.watch(favoritesProvider).contains(station.id);

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WaterThumb(imageUrl: station.imageUrl),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        station.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    if (station.isVerified) ...[
                      const SizedBox(width: 4),
                      const Icon(Icons.verified_rounded,
                          size: 17, color: AppColors.primary),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    _Meta(
                      icon: Icons.place_outlined,
                      text: '${distanceKm.toStringAsFixed(1)} كم',
                    ),
                    const SizedBox(width: 12),
                    _Meta(
                      icon: Icons.schedule_rounded,
                      text: '${station.etaMinFrom}–${station.etaMinTo} د',
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    RatingPill(
                        value: station.rating, count: station.ratingCount),
                    StatusBadge(
                      label: station.isOpenNow ? 'مفتوحة' : 'مغلقة',
                      tone: station.isOpenNow
                          ? BadgeTone.success
                          : BadgeTone.neutral,
                      dot: true,
                    ),
                    StatusBadge(
                      label: station.isFreeDelivery
                          ? 'توصيل مجاني'
                          : '${station.deliveryFee.toStringAsFixed(2)} د.أ',
                      tone: station.isFreeDelivery
                          ? BadgeTone.water
                          : BadgeTone.warning,
                      icon: Icons.local_shipping_outlined,
                    ),
                  ],
                ),
              ],
            ),
          ),
          // المفضلة بهدف لمس 44×44 وتأكيد لمسي.
          IconButton(
            onPressed: () {
              HapticFeedback.selectionClick();
              ref.read(favoritesProvider.notifier).toggleFavorite(station.id);
            },
            tooltip: isFav ? 'إزالة من المفضلة' : 'إضافة للمفضلة',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: Icon(
                isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                key: ValueKey(isFav),
                color: isFav ? AppColors.danger : AppColors.textTertiary,
                size: 23,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: AppColors.textSecondary),
        const SizedBox(width: 3),
        Text(
          text,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}
