import 'dart:async';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter/material.dart';

import 'skeletons.dart';

final _arabic = RegExp(r'[؀-ۿ]');

/// يحوّل أي خطأ إلى رسالة مفهومة للمستخدم، ويطبع التفاصيل التقنية للمطوّر فقط.
///
/// رسائلنا العربية (مثل «الرصيد غير كافٍ») تُعرض كما هي؛ أما أخطاء الشبكة
/// و Firebase والاستثناءات التقنية فتُترجم إلى جملة واضحة بلا رموز.
String friendlyError(Object? error) {
  if (error == null) return 'حدث خطأ غير متوقع، حاول مرة أخرى.';
  debugPrint('⚠️ $error');

  if (error is FirebaseException) {
    switch (error.code) {
      case 'unavailable':
      case 'network-request-failed':
      case 'deadline-exceeded':
        return 'تعذّر الاتصال بالإنترنت. تحقّق من الشبكة وحاول مجدداً.';
      case 'permission-denied':
      case 'unauthenticated':
        return 'ما عندك صلاحية لهذا الإجراء. سجّل الدخول من جديد إذا استمرت المشكلة.';
      case 'not-found':
        return 'العنصر غير موجود أو تم حذفه.';
      case 'resource-exhausted':
        return 'الخدمة مزدحمة حالياً، حاول بعد قليل.';
    }
    return 'حدث خطأ في الخادم، حاول مرة أخرى.';
  }

  if (error is TimeoutException) {
    return 'استغرق الطلب وقتاً طويلاً. تحقّق من الشبكة وحاول مجدداً.';
  }

  final text = error.toString();
  if (text.contains('SocketException') ||
      text.contains('Failed host lookup') ||
      text.contains('ClientException')) {
    return 'تعذّر الاتصال بالإنترنت. تحقّق من الشبكة وحاول مجدداً.';
  }

  // رسائلنا المكتوبة بالعربية مفهومة أصلاً — نعرضها بدون بادئة Exception.
  final cleaned = text.replaceFirst('Exception: ', '').trim();
  if (_arabic.hasMatch(cleaned) && cleaned.length < 200) return cleaned;

  return 'حدث خطأ غير متوقع، حاول مرة أخرى.';
}

/// حالة خطأ موحّدة لشاشة كاملة: رسالة مفهومة + زر «إعادة المحاولة».
class AppErrorView extends StatelessWidget {
  const AppErrorView({
    super.key,
    required this.error,
    this.onRetry,
    this.title = 'تعذّر التحميل',
  });

  final Object? error;
  final VoidCallback? onRetry;
  final String title;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.cloud_off_outlined,
      title: title,
      message: friendlyError(error),
      actionLabel: onRetry == null ? null : 'إعادة المحاولة',
      onAction: onRetry,
    );
  }
}
