import 'package:flutter/material.dart';

/// مقاسات نظام التصميم: زوايا، ظلال، مسافات — قيم ثابتة تتكرر بكل الشاشات
/// بدل أرقام عشوائية متفرقة.
class AppRadius {
  const AppRadius._();

  /// شرائح وحقول صغيرة.
  static const double sm = 10;

  /// الأزرار والحقول ومربعات الأيقونات.
  static const double md = 14;

  /// البطاقات.
  static const double lg = 18;

  /// الأوراق السفلية والحوارات.
  static const double xl = 24;

  static const BorderRadius card = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius control = BorderRadius.all(Radius.circular(md));
  static const BorderRadius sheet =
      BorderRadius.vertical(top: Radius.circular(xl));
}

/// ظلال زرقاء خفيفة بدل الأسود — كانعكاس الماء، تُبقي الواجهة هادئة.
class AppShadows {
  const AppShadows._();

  static const _tint = Color(0xFF0F4C81);

  /// للعناصر الصغيرة (أزرار أيقونات، شرائح).
  static final List<BoxShadow> sm = [
    BoxShadow(
      color: _tint.withValues(alpha: 0.06),
      blurRadius: 2,
      offset: const Offset(0, 1),
    ),
  ];

  /// للبطاقات.
  static final List<BoxShadow> md = [
    BoxShadow(
      color: _tint.withValues(alpha: 0.05),
      blurRadius: 2,
      offset: const Offset(0, 1),
    ),
    BoxShadow(
      color: _tint.withValues(alpha: 0.08),
      blurRadius: 24,
      offset: const Offset(0, 8),
    ),
  ];

  /// للعناصر العائمة (شريط التنقّل، شريط السلة، الأوراق).
  static final List<BoxShadow> lg = [
    BoxShadow(
      color: _tint.withValues(alpha: 0.16),
      blurRadius: 32,
      offset: const Offset(0, 12),
    ),
  ];

  /// توهّج أزرق تحت الزر الأساسي.
  static final List<BoxShadow> primaryGlow = [
    BoxShadow(
      color: const Color(0xFF1E7BC8).withValues(alpha: 0.28),
      blurRadius: 20,
      offset: const Offset(0, 8),
    ),
  ];
}

/// تدرّجات «مائية» هادئة لرؤوس الشاشات وصور المحطات البديلة.
class AppGradients {
  const AppGradients._();

  /// رأس سماوي فاتح يذوب في خلفية الصفحة.
  static const LinearGradient header = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFE3F1FC), Color(0xFFF5F9FC)],
  );

  /// صورة بديلة للمحطة/المنتج: ماء صافٍ.
  static const LinearGradient water = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [Color(0xFFDCEEFB), Color(0xFF9CCBF0)],
  );

  /// خلفية صورة المحطة الكبيرة.
  static const LinearGradient hero = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [Color(0xFF9CCBF0), Color(0xFF4BA3E3), Color(0xFF1E7BC8)],
    stops: [0, 0.55, 1],
  );

  /// الصورة الرمزية للمستخدم.
  static const LinearGradient avatar = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [Color(0xFFB9DDF6), Color(0xFF4BA3E3)],
  );
}
