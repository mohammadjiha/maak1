import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';

/// نافذة تأكيد موحّدة للإجراءات المهمّة (إلغاء/حذف/رفض/خروج)، كورقة تطلع
/// من أسفل الشاشة: الأزرار قريبة من الإبهام وتُستخدم بيد واحدة.
///
/// تعيد true عند التأكيد. زر التأكيد بعرض كامل في الأعلى (أحمر للإجراء
/// الخطِر، أزرق للعادي)، و«تراجع» تحته. السحب لأسفل أو الضغط خارجها = تراجع.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'تأكيد',
  String cancelLabel = 'تراجع',
  bool destructive = true,
  IconData icon = Icons.warning_amber_rounded,
  /// لون مخصّص لزر التأكيد والأيقونة (مثل الأخضر لتأكيد الاستلام).
  Color? accent,
  Color? accentSoft,
  /// false = يجب اختيار أحد الزرّين (لا سحب ولا ضغط خارج الورقة).
  bool dismissible = true,
}) async {
  final color =
      accent ?? (destructive ? AppColors.danger : AppColors.primary);
  final soft =
      accentSoft ?? (destructive ? AppColors.dangerSoft : AppColors.water50);

  final ok = await showModalBottomSheet<bool>(
    context: context,
    isDismissible: dismissible,
    enableDrag: dismissible,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheet),
    showDragHandle: dismissible,
    useSafeArea: true,
    builder: (ctx) => PopScope(
      canPop: dismissible,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, dismissible ? 0 : 24, 20, 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration:
                          BoxDecoration(color: soft, shape: BoxShape.circle),
                      child: Icon(icon, color: color, size: 26),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 2),
                          Text(
                            title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 18,
                              height: 1.35,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          if (message.trim().isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              message,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 14,
                                height: 1.6,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                SizedBox(height: dismissible ? 22 : 26),
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: color,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(52),
                    shape: const RoundedRectangleBorder(
                        borderRadius: AppRadius.control),
                    textStyle: const TextStyle(
                        fontSize: 15.5, fontWeight: FontWeight.w700),
                  ),
                  child: Text(confirmLabel),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                    minimumSize: const Size.fromHeight(50),
                    shape: const RoundedRectangleBorder(
                        borderRadius: AppRadius.control),
                    textStyle: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  child: Text(cancelLabel),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  return ok ?? false;
}
