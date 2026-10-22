import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// حقل نصي بعنوان فوقه — يعتمد شكل الحقل من الثيم (أبيض، حواف 14،
/// إطار أزرق عند التركيز، أحمر عند الخطأ).
class AuthTextField extends StatelessWidget {
  const AuthTextField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.keyboardType,
    this.obscure = false,
    this.onToggleObscure,
    this.errorText,
    this.helperText,
    this.autofillHints,
    this.onSubmitted,
    this.prefixIcon,
    this.textInputAction,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboardType;
  final bool obscure;
  final VoidCallback? onToggleObscure;
  final String? errorText;
  final String? helperText;
  final List<String>? autofillHints;
  final VoidCallback? onSubmitted;
  final IconData? prefixIcon;
  final TextInputAction? textInputAction;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          obscureText: obscure,
          autofillHints: autofillHints,
          textInputAction: textInputAction,
          onSubmitted: (_) => onSubmitted?.call(),
          decoration: InputDecoration(
            hintText: hint,
            errorText: errorText,
            helperText: helperText,
            prefixIcon: prefixIcon == null
                ? null
                : Icon(prefixIcon, size: 20, color: AppColors.textSecondary),
            suffixIcon: onToggleObscure == null
                ? null
                : IconButton(
                    onPressed: onToggleObscure,
                    tooltip: obscure ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
                    icon: Icon(
                      obscure
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: AppColors.textSecondary,
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// تحقق مشترك من صيغة البريد الإلكتروني.
String? validateEmail(String value) {
  final email = value.trim();
  if (email.isEmpty) return 'أدخل بريدك الإلكتروني.';
  if (!RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$').hasMatch(email)) {
    return 'صيغة البريد الإلكتروني غير صحيحة.';
  }
  return null;
}
