import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// مؤشر الصفحات: النقطة النشطة تتمدد كشريط.
class PageDots extends StatelessWidget {
  const PageDots({
    super.key,
    required this.count,
    required this.activeIndex,
  });

  final int count;
  final int activeIndex;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'الصفحة ${activeIndex + 1} من $count',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(count, (index) {
          final isActive = index == activeIndex;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            height: 8,
            width: isActive ? 26 : 8,
            decoration: BoxDecoration(
              color: isActive ? AppColors.primary : AppColors.water200,
              borderRadius: BorderRadius.circular(4),
            ),
          );
        }),
      ),
    );
  }
}
