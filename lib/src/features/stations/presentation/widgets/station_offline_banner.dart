import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';

/// شريط «غير متصل»: ما يظهر من بيانات المحطة ومنتجاتها آخر نسخة وصلت الجهاز،
/// وقد يكون صاحبها غيّرها. يختفي وحده عند عودة الاتصال ووصول النسخة الحالية.
class StationOfflineBanner extends StatelessWidget {
  const StationOfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.water50,
        borderRadius: AppRadius.control,
      ),
      child: const Row(
        children: [
          Icon(Icons.cloud_off_rounded, color: AppColors.primaryDark, size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'أنت غير متصل. المعروض آخر ما وصلنا من المحطة وقد لا يكون '
              'محدّثاً، وسنحدّثه حال عودة الاتصال.',
              style: TextStyle(
                fontSize: 12.5,
                color: AppColors.primaryDark,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
