import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// شريط علوي بسيط: زر رجوع (سهم) على اليمين وزر "تخطّي" على اليسار،
/// مطابق لترتيب التصميم في وضع RTL.
class AppTopBar extends StatelessWidget {
  const AppTopBar({super.key, this.onBack, this.onSkip});

  final VoidCallback? onBack;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // زر الرجوع في بداية السطر: يمين الشاشة بالعربية.
          // arrow_back ينعكس تلقائياً في RTL فيشير إلى اليمين.
          if (onBack != null)
            IconButton(
              onPressed: onBack,
              tooltip: 'رجوع',
              icon: const Icon(
                Icons.arrow_back,
                color: AppColors.textPrimary,
              ),
            )
          else
            const SizedBox(width: 8),
          if (onSkip != null)
            TextButton(onPressed: onSkip, child: const Text('تخطّي'))
          else
            const SizedBox(width: 8),
        ],
      ),
    );
  }
}
