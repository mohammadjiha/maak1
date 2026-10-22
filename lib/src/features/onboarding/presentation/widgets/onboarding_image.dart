import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';

/// بطاقة الرسمة التوضيحية (4:3) بزوايا ناعمة وظل أزرق خفيف.
/// تعرض بديلاً مائياً إذا لم تُضَف الصورة بعد.
class OnboardingImage extends StatelessWidget {
  const OnboardingImage({super.key, required this.asset});

  final String asset;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(28),
          boxShadow: AppShadows.lg,
        ),
        clipBehavior: Clip.antiAlias,
        child: Image.asset(
          asset,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const _MissingAssetPlaceholder(),
        ),
      ),
    );
  }
}

class _MissingAssetPlaceholder extends StatelessWidget {
  const _MissingAssetPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(gradient: AppGradients.water),
      child: Center(
        child: Icon(Icons.water_drop_rounded, size: 72, color: Colors.white),
      ),
    );
  }
}
