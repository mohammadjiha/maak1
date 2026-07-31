import 'package:flutter/material.dart';

/// ألوان التطبيق مستخرجة من تصميم Figma.
class AppColors {
  const AppColors._();

  static const Color primary = Color(0xFF2B8FD8);
  static const Color primaryDark = Color(0xFF1E6FAE);
  static const Color navy = Color(0xFF0E2C4B);

  static const Color background = Color(0xFFF7FAFD);
  static const Color surface = Color(0xFFFFFFFF);
  /// خلفية بطاقة الرسمة — مطابقة لخلفية الصور المصدَّرة حتى لا تظهر حواف.
  static const Color cardSurface = Color(0xFFFBFCFE);

  static const Color textPrimary = Color(0xFF0E2C4B);
  static const Color textSecondary = Color(0xFF6B7F94);

  static const Color dotInactive = Color(0xFFD3DEE7);
  static const Color border = Color(0xFFE3EBF2);
}
