import 'package:flutter/material.dart';

/// ألوان غيث — أسلوب «مائي نقي وهادئ» مشتق من شعار القطرة الزرقاء.
///
/// قاعدة 60-30-10: خلفيات بيضاء مزرقّة (60٪)، نص كحلي (30٪)، أزرق الماء
/// للتمييز والأزرار فقط (10٪). لون تمييز واحد — لا ألوان متنافسة.
class AppColors {
  const AppColors._();

  // ── أزرق الماء (لون التمييز الوحيد) ──
  static const Color water50 = Color(0xFFEEF7FD);
  static const Color water100 = Color(0xFFDCEEFB);
  static const Color water200 = Color(0xFFB9DDF6);
  static const Color water400 = Color(0xFF4BA3E3);

  /// الأزرار والروابط والعناصر النشطة (تباين 4.6:1 مع الأبيض).
  static const Color primary = Color(0xFF1971BB);
  static const Color primaryDark = Color(0xFF155E9C);

  /// أزرق عميق للعناوين البارزة والأزرار الداكنة وشريط السلة.
  static const Color navy = Color(0xFF0F4C81);

  // ── الأسطح ──
  static const Color background = Color(0xFFF5F9FC);
  static const Color surface = Color(0xFFFFFFFF);
  /// خلفية بطاقة الرسمة — مطابقة لخلفية الصور المصدَّرة حتى لا تظهر حواف.
  static const Color cardSurface = Color(0xFFFBFDFF);
  /// خلفية مربعات الأرقام والحقول الثانوية داخل البطاقات.
  static const Color muted = Color(0xFFF1F6FA);

  // ── النصوص ──
  static const Color textPrimary = Color(0xFF0B2540);
  static const Color textSecondary = Color(0xFF5B7189);
  static const Color textTertiary = Color(0xFF7C90A3);

  // ── خطوط وفواصل ──
  static const Color border = Color(0xFFE4EDF5);
  static const Color dotInactive = Color(0xFFD3DEE7);

  // ── ألوان دلالية (للحالات فقط، لا للزينة) ──
  static const Color success = Color(0xFF12A27A);
  static const Color successSoft = Color(0xFFE7F7F1);
  static const Color successInk = Color(0xFF0B7A5B);
  static const Color warning = Color(0xFFC77D12);
  static const Color warningSoft = Color(0xFFFDF4E5);

  /// نص على خلفية تحذير فاتحة (تباين ≥ 4.5).
  static const Color warningInk = Color(0xFF8A5608);
  static const Color danger = Color(0xFFC93339);
  static const Color dangerSoft = Color(0xFFFDECEC);

  /// نص على خلفية خطر فاتحة (تباين ≥ 4.5).
  static const Color dangerInk = Color(0xFFA82C31);
  static const Color star = Color(0xFFF5B300);
}
