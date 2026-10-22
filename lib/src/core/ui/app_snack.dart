import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// نوع التنبيه المنبثق (يحدّد اللون والأيقونة).
enum SnackType { success, error, info }

/// تنبيه منبثق موحّد بستايل التطبيق: بطاقة عائمة بحواف دائرية، أيقونة ملوّنة،
/// ونص واضح — بدل شريط SnackBar الافتراضي.
///
/// [actionLabel] و[onAction] يضيفان زراً (مثل «تراجع») داخل التنبيه.
void showAppSnack(
  BuildContext context,
  String message, {
  SnackType type = SnackType.info,
  Duration duration = const Duration(seconds: 3),
  String? actionLabel,
  VoidCallback? onAction,
}) {
  showAppSnackOn(
    ScaffoldMessenger.of(context),
    message,
    type: type,
    duration: duration,
    actionLabel: actionLabel,
    onAction: onAction,
  );
}

/// نفس [showAppSnack] لكن على [ScaffoldMessengerState] محفوظ مسبقاً — يفيد
/// بعد عملية async قد تُزيل الويدجت الذي بدأها من الشجرة.
void showAppSnackOn(
  ScaffoldMessengerState messenger,
  String message, {
  SnackType type = SnackType.info,
  Duration duration = const Duration(seconds: 3),
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final (IconData icon, Color color) = switch (type) {
    SnackType.success => (Icons.check_circle_rounded, const Color(0xFF2E9E5B)),
    SnackType.error => (Icons.error_rounded, const Color(0xFFE53935)),
    SnackType.info => (Icons.info_rounded, AppColors.primary),
  };

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.white,
        elevation: 8,
        duration: duration,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: color.withValues(alpha: 0.25)),
        ),
        content: Directionality(
          textDirection: TextDirection.rtl,
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: AppColors.navy,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () {
                    messenger.hideCurrentSnackBar();
                    onAction();
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    textStyle: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  child: Text(actionLabel),
                ),
              ],
            ],
          ),
        ),
      ),
    );
}
