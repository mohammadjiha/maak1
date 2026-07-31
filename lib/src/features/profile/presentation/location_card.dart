import 'package:flutter/material.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';

/// بطاقة طلب إذن الموقع، مع حالة "تم التحديد" بعد النجاح.
class LocationCard extends StatelessWidget {
  const LocationCard({
    super.key,
    required this.onRequest,
    required this.onManual,
    required this.isLoading,
    this.latitude,
    this.longitude,
    this.errorText,
  });

  final VoidCallback onRequest;
  final VoidCallback onManual;
  final bool isLoading;
  final double? latitude;
  final double? longitude;
  final String? errorText;

  bool get _hasLocation => latitude != null && longitude != null;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(context.scale(16)),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _hasLocation ? Colors.green.shade600 : AppColors.primary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _hasLocation ? Icons.check : Icons.location_on_outlined,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _hasLocation
                          ? 'تم تحديد موقعك'
                          : 'السماح بالوصول إلى موقعك',
                      style: TextStyle(
                        fontSize: context.scale(15),
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _hasLocation
                          ? 'سنستخدمه لعرض أقرب المحطات إليك.'
                          : 'نستخدم موقعك لعرض المحطات القريبة وتحديد عنوان '
                              'التوصيل بدقة عالية.',
                      style: TextStyle(
                        fontSize: context.scale(12),
                        color: AppColors.textSecondary,
                        height: 1.6,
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
              style: TextStyle(color: Colors.red.shade600, fontSize: 12),
            ),
          ],
          if (!_hasLocation) ...[
            SizedBox(height: context.scale(14)),
            ElevatedButton.icon(
              onPressed: isLoading ? null : onRequest,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryDark,
                minimumSize: const Size.fromHeight(46),
              ),
              icon: isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.my_location, size: 18),
              label: const Text('السماح بالموقع'),
            ),
            TextButton(
              onPressed: onManual,
              style: TextButton.styleFrom(foregroundColor: AppColors.primary),
              child: const Text('تحديد الموقع يدوياً'),
            ),
          ],
        ],
      ),
    );
  }
}
