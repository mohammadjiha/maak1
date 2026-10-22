import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/ds.dart';

/// بطاقة «موقعك الحالي» الاختيارية: تحسّن ترتيب المحطات الأقرب، ويمكن
/// تخطّيها لأن المحافظة والمنطقة تكفيان لإنشاء الحساب.
class LocationCard extends StatelessWidget {
  const LocationCard({
    super.key,
    required this.onRequest,
    required this.isLoading,
    this.latitude,
    this.longitude,
    this.errorText,
  });

  final VoidCallback onRequest;
  final bool isLoading;
  final double? latitude;
  final double? longitude;
  final String? errorText;

  bool get _hasLocation => latitude != null && longitude != null;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _hasLocation ? AppColors.successSoft : AppColors.water50,
        borderRadius: AppRadius.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  _hasLocation
                      ? Icons.check_circle_rounded
                      : Icons.my_location_rounded,
                  color: _hasLocation ? AppColors.successInk : AppColors.primary,
                  size: 22,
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
                            _hasLocation ? 'تم تحديد موقعك' : 'موقعك الحالي',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        if (!_hasLocation) ...[
                          const SizedBox(width: 6),
                          const StatusBadge(
                              label: 'اختياري', tone: BadgeTone.neutral),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _hasLocation
                          ? 'بنستخدمه لعرض أقرب المحطات إليك.'
                          : 'يساعدنا نرتّب المحطات من الأقرب لك.',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (errorText != null) ...[
            const SizedBox(height: 10),
            Text(
              errorText!,
              style: const TextStyle(color: AppColors.dangerInk, fontSize: 12.5),
            ),
          ],
          if (!_hasLocation) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: isLoading ? null : onRequest,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                backgroundColor: AppColors.surface,
                side: BorderSide.none,
                foregroundColor: AppColors.primaryDark,
              ),
              icon: isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.near_me_rounded, size: 18),
              label: const Text('استخدم موقعي الحالي'),
            ),
          ],
        ],
      ),
    );
  }
}
