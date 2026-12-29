import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/ui/ds.dart';
import '../../domain/station.dart';

/// رأس صفحة المحطة: صورة الواجهة (أو ماء صافٍ بديل) تنتهي بموجة، وأزرار
/// زجاجية للرجوع والمشاركة والمفضلة، ثم بطاقة معلومات عائمة فوق الموجة.
class StationHero extends StatelessWidget {
  const StationHero({
    super.key,
    required this.station,
    required this.distanceKm,
    required this.isFavorite,
    required this.onBack,
    required this.onShare,
    required this.onToggleFavorite,
  });

  final Station station;
  final double distanceKm;
  final bool isFavorite;
  final VoidCallback onBack;
  final VoidCallback onShare;
  final VoidCallback onToggleFavorite;

  static const _heroHeight = 230.0;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;

    return Stack(
      children: [
        // الصورة + الموجة
        SizedBox(
          height: _heroHeight + top,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (station.imageUrl.isEmpty)
                const _WaterBackdrop()
              else
                Image.network(
                  station.imageUrl,
                  fit: BoxFit.cover,
                  // فكّ الترميز بعرض الشاشة فقط بدل دقّة الصورة الأصلية.
                  cacheWidth: (MediaQuery.sizeOf(context).width *
                          MediaQuery.devicePixelRatioOf(context))
                      .round(),
                  errorBuilder: (_, _, _) => const _WaterBackdrop(),
                  loadingBuilder: (context, child, progress) =>
                      progress == null ? child : const _WaterBackdrop(),
                ),
              // تظليل خفيف أعلى الصورة كي تبقى الأزرار مقروءة.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.center,
                    colors: [Color(0x330B2540), Colors.transparent],
                  ),
                ),
              ),
              const Positioned(
                left: 0,
                right: 0,
                bottom: -1,
                child: WaterWave(height: 64),
              ),
            ],
          ),
        ),
        // الأزرار الزجاجية
        Positioned(
          top: top + 8,
          left: 16,
          right: 16,
          child: Row(
            children: [
              _GlassButton(
                // arrow_back يُعكس تلقائياً في RTL فيشير لليمين.
                icon: Icons.arrow_back_rounded,
                tooltip: 'رجوع',
                onTap: onBack,
              ),
              const Spacer(),
              _GlassButton(
                icon: Icons.ios_share_rounded,
                tooltip: 'مشاركة',
                onTap: onShare,
              ),
              const SizedBox(width: 8),
              _GlassButton(
                icon: isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: isFavorite ? AppColors.danger : AppColors.textPrimary,
                tooltip: isFavorite ? 'إزالة من المفضلة' : 'إضافة للمفضلة',
                onTap: onToggleFavorite,
              ),
            ],
          ),
        ),
        // بطاقة المعلومات العائمة
        Padding(
          padding: EdgeInsets.fromLTRB(16, _heroHeight + top - 70, 16, 0),
          child: _InfoCard(station: station, distanceKm: distanceKm),
        ),
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.station, required this.distanceKm});

  final Station station;
  final double distanceKm;

  @override
  Widget build(BuildContext context) {
    // «مفتوحة» تجمع المفتاح اليدوي وساعات العمل؛ «تفتح الساعة…» فقط حين
    // يكون الإغلاق بسبب الساعات (الإغلاق اليدوي لا نعرف متى ينتهي).
    final openNow = station.isOpenNow;
    final hours = openNow
        ? (station.hasWorkingHours
            ? 'مفتوحة · حتى ‎${station.closesAt}'
            : 'مفتوحة الآن')
        : (station.closedManually || !station.hasWorkingHours
            ? 'مغلقة الآن'
            : 'مغلقة · تفتح ‎${station.opensAt}');

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: AppShadows.sm,
                ),
                child: WaterThumb(
                  imageUrl: station.logoUrl,
                  size: 56,
                  radius: 15,
                ),
              ),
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
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                            ),
                          ),
                        ),
                        if (station.isVerified) ...[
                          const SizedBox(width: 5),
                          const Tooltip(
                            message: 'محطة موثّقة',
                            child: Icon(Icons.verified_rounded,
                                size: 19, color: AppColors.primary),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusBadge(
                          label: hours,
                          tone: openNow
                              ? BadgeTone.success
                              : BadgeTone.neutral,
                          dot: true,
                        ),
                        RatingPill(
                            value: station.rating,
                            count: station.ratingCount),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (station.fullAddress.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.place_outlined,
                    size: 16, color: AppColors.textSecondary),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    station.fullAddress,
                    style: const TextStyle(
                        fontSize: 12.5, color: AppColors.textSecondary),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              _Stat(
                value: '${station.etaMinFrom}–${station.etaMinTo}',
                label: 'دقيقة',
              ),
              const SizedBox(width: 8),
              _Stat(value: distanceKm.toStringAsFixed(1), label: 'كم'),
              const SizedBox(width: 8),
              _Stat(
                value: station.isFreeDelivery
                    ? 'مجاني'
                    : station.deliveryFee.toStringAsFixed(2),
                label: station.isFreeDelivery ? 'التوصيل' : 'د.أ توصيل',
                highlight: station.isFreeDelivery,
              ),
              if (station.minOrderGallons > 0) ...[
                const SizedBox(width: 8),
                _Stat(
                  value: '${station.minOrderGallons}',
                  label: 'قطع أقل طلب',
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.value,
    required this.label,
    this.highlight = false,
  });

  final String value;
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: highlight ? AppColors.successInk : AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                  fontSize: 11, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// بديل الصورة: ماء صافٍ بتدرّج أزرق وقطرة كبيرة شفافة.
class _WaterBackdrop extends StatelessWidget {
  const _WaterBackdrop();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: AppGradients.hero),
      alignment: const Alignment(0, -0.2),
      child: Icon(
        Icons.water_drop_rounded,
        size: 96,
        color: Colors.white.withValues(alpha: 0.35),
      ),
    );
  }
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color = AppColors.textPrimary,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(icon, size: 21, color: color),
          ),
        ),
      ),
    );
  }
}
