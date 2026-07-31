import 'package:flutter/material.dart';

/// نقاط الكسر المعتمدة في التطبيق.
enum ScreenSize { small, medium, large, tablet }

extension ResponsiveContext on BuildContext {
  Size get _size => MediaQuery.sizeOf(this);

  double get screenWidth => _size.width;
  double get screenHeight => _size.height;

  ScreenSize get screenSize {
    final w = screenWidth;
    if (w >= 720) return ScreenSize.tablet;
    if (w >= 420) return ScreenSize.large;
    if (w >= 360) return ScreenSize.medium;
    return ScreenSize.small;
  }

  bool get isTablet => screenSize == ScreenSize.tablet;

  /// يرجّع القيمة المناسبة حسب حجم الشاشة، مع الرجوع للقيمة الأساسية.
  T responsive<T>({
    required T base,
    T? medium,
    T? large,
    T? tablet,
  }) {
    switch (screenSize) {
      case ScreenSize.small:
        return base;
      case ScreenSize.medium:
        return medium ?? base;
      case ScreenSize.large:
        return large ?? medium ?? base;
      case ScreenSize.tablet:
        return tablet ?? large ?? medium ?? base;
    }
  }

  /// مقياس خطّي بمرجعية عرض 390 (iPhone 14) مع حدود قصوى حتى لا يتضخم على التابلت.
  double scale(double value) {
    final factor = (screenWidth / 390).clamp(0.85, 1.25);
    return value * factor;
  }

  /// الهوامش الجانبية للصفحة.
  double get pagePadding => responsive(base: 20, medium: 24, large: 24, tablet: 40);
}

/// يحصر المحتوى بعرض مريح للقراءة على الشاشات العريضة.
class ResponsiveCenter extends StatelessWidget {
  const ResponsiveCenter({
    super.key,
    required this.child,
    this.maxWidth = 560,
    this.alignment = Alignment.topCenter,
  });

  final Widget child;
  final double maxWidth;

  /// التوسيط أفقي فقط افتراضياً؛ المحتوى يبدأ من أعلى الشاشة.
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
