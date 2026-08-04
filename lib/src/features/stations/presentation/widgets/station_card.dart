import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/responsive/responsive.dart';
import '../../../../core/theme/app_colors.dart';
import '../../application/favorites_provider.dart';
import '../../domain/station.dart';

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
    
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: EdgeInsets.all(context.scale(14)),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // صورة المحطة (تظهر على اليمين في واجهة العربي RTL)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 80,
                height: 80,
                color: Colors.grey.shade100,
                child: station.imageUrl.isNotEmpty
                    ? Image.network(station.imageUrl, fit: BoxFit.cover, errorBuilder: (_,__,___) => const Icon(Icons.water_drop, color: Colors.grey))
                    : const Icon(Icons.water_drop, size: 40, color: Colors.grey),
              ),
            ),
            SizedBox(width: context.scale(12)),
            
            // التفاصيل (الوسط)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          station.name,
                          style: TextStyle(
                            fontSize: context.scale(16),
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (station.isVerified) ...[
                        const SizedBox(width: 4),
                        const SizedBox(
                          width: 24,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Icon(Icons.verified, color: AppColors.primary, size: 20),
                          ),
                        ),
                      ],
                    ],
                  ),
                  SizedBox(height: context.scale(4)),
                  _Rating(value: station.rating, count: station.ratingCount),
                  SizedBox(height: context.scale(8)),
                  
                  // المسافة والوقت
                  Row(
                    children: [
                      Icon(Icons.location_on_outlined, size: 14, color: Colors.grey.shade600),
                      const SizedBox(width: 2),
                      Text(
                        '${distanceKm.toStringAsFixed(1)} كم',
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                      ),
                      const SizedBox(width: 8),
                      Icon(Icons.access_time, size: 14, color: Colors.grey.shade600),
                      const SizedBox(width: 2),
                      Text(
                        '${station.etaMinFrom}-${station.etaMinTo} دقيقة',
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                  SizedBox(height: context.scale(12)),
                  
                  // التوصيل والحالة والمفضلة
                  Row(
                    children: [
                      Text(
                        station.isFreeDelivery
                            ? 'توصيل مجاني'
                            : '${station.deliveryFee.toStringAsFixed(2)} د.أ توصيل',
                        style: TextStyle(
                          fontSize: context.scale(12),
                          fontWeight: FontWeight.w700,
                          color: station.isFreeDelivery
                              ? AppColors.primaryDark
                              : AppColors.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      _OpenState(isOpen: station.isOpen),
                      const SizedBox(width: 12),
                      
                      // أيقونة المفضلة (تظهر تحت في واجهة العربي RTL)
                      GestureDetector(
                        onTap: () {
                          ref.read(favoritesProvider.notifier).toggleFavorite(station.id);
                        },
                        child: SizedBox(
                          width: 24,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Icon(
                              isFav ? Icons.favorite : Icons.favorite_border,
                              color: isFav ? Colors.red : Colors.grey.shade400,
                              size: 24,
                            ),
                          ),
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

class _Badge extends StatelessWidget {
  const _Badge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppColors.primaryDark,
        ),
      ),
    );
  }
}

class _Rating extends StatelessWidget {
  const _Rating({required this.value, required this.count});

  final double value;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          value.toStringAsFixed(1),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(width: 4),
        Icon(Icons.star_rounded, size: 16, color: Colors.amber.shade600),
        if (count > 0) ...[
          const SizedBox(width: 4),
          Text(
            '($count)',
            style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
        ],
      ],
    );
  }
}

class _OpenState extends StatelessWidget {
  const _OpenState({required this.isOpen});

  final bool isOpen;

  @override
  Widget build(BuildContext context) {
    final color = isOpen ? Colors.green.shade600 : AppColors.textSecondary;
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          isOpen ? 'متاح الآن' : 'مغلقة',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}
