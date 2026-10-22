import 'package:flutter/material.dart';

import '../../../../core/responsive/responsive.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/ui/ds.dart';

/// هيكل موحّد لكل شاشات الدخول والتسجيل: خلفية مائية فاتحة من الأعلى،
/// زر رجوع مربّع، شارة/شعار، عنوان كبير وشرح قصير، ثم المحتوى.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.subtitleWidget,
    this.hero,
    this.onBack,
    this.trailing,
    this.bottom,
    this.centerHeader = false,
  });

  final String title;
  final String? subtitle;

  /// بديل للشرح حين يحتاج تنسيقاً (رقم بلون مختلف مثلاً).
  final Widget? subtitleWidget;

  /// شعار أو شارة أيقونة فوق العنوان.
  final Widget? hero;

  /// null = بلا زر رجوع (الشاشة الأولى في التدفّق).
  final VoidCallback? onBack;

  /// عنصر في الطرف الآخر من الشريط العلوي (مثل «تخطّي»).
  final Widget? trailing;

  /// منطقة مثبّتة أسفل الشاشة (زر المتابعة الرئيسي مثلاً).
  final Widget? bottom;

  final bool centerHeader;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final align =
        centerHeader ? CrossAxisAlignment.center : CrossAxisAlignment.start;
    final textAlign = centerHeader ? TextAlign.center : TextAlign.start;

    return Scaffold(
      body: Stack(
        children: [
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 360,
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: AppGradients.header),
            ),
          ),
          SafeArea(
            child: ResponsiveCenter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                        context.pagePadding, 8, context.pagePadding, 0),
                    child: SizedBox(
                      height: 46,
                      child: Row(
                        children: [
                          if (onBack != null)
                            AppIconButton(
                              // arrow_back يُعكس تلقائياً في RTL فيشير لليمين.
                              icon: Icons.arrow_back_rounded,
                              tooltip: 'رجوع',
                              size: 44,
                              onTap: onBack,
                            ),
                          const Spacer(),
                          ?trailing,
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.fromLTRB(
                          context.pagePadding, 12, context.pagePadding, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Column(
                            crossAxisAlignment: align,
                            children: [
                              if (hero != null) ...[
                                hero!,
                                const SizedBox(height: 20),
                              ],
                              Text(
                                title,
                                textAlign: textAlign,
                                style: const TextStyle(
                                  fontSize: 26,
                                  height: 1.35,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              if (subtitleWidget != null || subtitle != null) ...[
                                const SizedBox(height: 8),
                                subtitleWidget ??
                                    Text(
                                      subtitle!,
                                      textAlign: textAlign,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        height: 1.6,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 28),
                          ...children,
                        ],
                      ),
                    ),
                  ),
                  if (bottom != null)
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                          context.pagePadding, 8, context.pagePadding, 16),
                      child: bottom,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// شارة دائرية بتدرّج مائي وأيقونة بيضاء — تعرّف بموضوع الشاشة.
class AuthBadge extends StatelessWidget {
  const AuthBadge({super.key, required this.icon, this.size = 72});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size + 18,
      height: size + 18,
      decoration: const BoxDecoration(
        color: AppColors.water100,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: AppGradients.hero,
          boxShadow: AppShadows.primaryGlow,
        ),
        child: Icon(icon, color: Colors.white, size: size * 0.46),
      ),
    );
  }
}

/// شعار غيث بحجم مناسب للشاشات الداخلية.
class AuthLogo extends StatelessWidget {
  const AuthLogo({super.key, this.size = 96});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/images/logo.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => AuthBadge(
        icon: Icons.water_drop_rounded,
        size: size * 0.75,
      ),
    );
  }
}

/// رسالة خطأ موحّدة تحت الحقول أو الأزرار.
class AuthErrorBanner extends StatelessWidget {
  const AuthErrorBanner({
    super.key,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: AppRadius.control,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(Icons.error_outline_rounded,
                    size: 18, color: AppColors.danger),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: AppColors.dangerInk,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
          if (actionLabel != null && onAction != null)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ),
        ],
      ),
    );
  }
}

/// زر رئيسي يعرض مؤشّر تحميل مكان النص أثناء العمل.
class LoadingButton extends StatelessWidget {
  const LoadingButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final child = loading
        ? const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: Colors.white,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label),
              if (icon != null) ...[
                const SizedBox(width: 8),
                Icon(icon, size: 19),
              ],
            ],
          );
    return ElevatedButton(
      onPressed: loading ? null : onPressed,
      style: ElevatedButton.styleFrom(
        // لا نُبهت الزر أثناء التحميل كي لا يبدو معطّلاً.
        disabledBackgroundColor:
            loading ? AppColors.primary : AppColors.primary.withValues(alpha: 0.35),
        disabledForegroundColor: Colors.white,
      ),
      child: child,
    );
  }
}
