import 'package:flutter/material.dart';

import '../../../../core/responsive/responsive.dart';
import '../../../../core/theme/app_colors.dart';

/// بطاقة الرسمة التوضيحية. تعرض عنصراً بديلاً إذا لم تُضَف الصورة بعد.
class OnboardingImage extends StatelessWidget {
  const OnboardingImage({super.key, required this.asset});

  final String asset;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.cardSurface,
          borderRadius: BorderRadius.circular(context.scale(24)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Image.asset(
          asset,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stack) => const _MissingAssetPlaceholder(),
        ),
      ),
    );
  }
}

class _MissingAssetPlaceholder extends StatelessWidget {
  const _MissingAssetPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Icon(
        Icons.water_drop_outlined,
        size: 64,
        color: AppColors.dotInactive,
      ),
    );
  }
}
