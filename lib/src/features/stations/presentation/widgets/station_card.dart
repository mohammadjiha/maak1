import 'package:flutter/material.dart';

import '../../../../core/responsive/responsive.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/station.dart';

class StationCard extends StatelessWidget {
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
  Widget build(BuildContext context) {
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (station.isVerified) const _Badge(label: 'موثوقة'),
                const Spacer(),
                _Rating(value: station.rating, count: station.ratingCount),
              ],
            ),
            SizedBox(height: context.scale(8)),
            Text(
              station.name,
              style: TextStyle(
                fontSize: context.scale(16),
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            SizedBox(height: context.scale(6)),
            Text(
              '${distanceKm.toStringAsFixed(1)} كم  •  '
              '${station.etaMinFrom}-${station.etaMinTo} دقيقة',
              style: TextStyle(
                fontSize: context.scale(13),
                color: AppColors.textSecondary,
              ),
            ),
            SizedBox(height: context.scale(10)),
            Row(
              children: [
                Text(
                  station.isFreeDelivery
                      ? 'توصيل مجاني'
                      : '${station.deliveryFee.toStringAsFixed(2)} د.أ توصيل',
                  style: TextStyle(
                    fontSize: context.scale(13),
                    fontWeight: FontWeight.w700,
                    color: station.isFreeDelivery
                        ? Colors.green.shade700
                        : AppColors.textPrimary,
                  ),
                ),
                const Spacer(),
                _OpenState(isOpen: station.isOpen),
              ],
            ),
            if (station.minOrderGallons > 0) ...[
              SizedBox(height: context.scale(6)),
              Text(
                'أقل طلب: ${station.minOrderGallons} جالون',
                style: TextStyle(
                  fontSize: context.scale(12),
                  color: AppColors.textSecondary,
                ),
              ),
            ],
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
