import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../auth/application/email_auth_controller.dart';
import '../../auth/presentation/email_login_screen.dart';
import '../../auth/presentation/widgets/auth_scaffold.dart';
import '../../drivers/application/driver_signup_intent.dart';
import '../application/account_type_providers.dart';
import '../domain/account_type.dart';

/// أول شاشة لغير المسجّل: سؤال واحد فقط. الضغط على النوع يفتح صفحة البريد
/// مباشرة، والدخول وإنشاء الحساب داخلها.
class AccountTypeScreen extends ConsumerStatefulWidget {
  const AccountTypeScreen({super.key});

  @override
  ConsumerState<AccountTypeScreen> createState() => _AccountTypeScreenState();
}

class _AccountTypeScreenState extends ConsumerState<AccountTypeScreen> {
  bool _opening = false;

  /// [asDriver]: المندوب يدخل بحساب عميل، ثم يكتب رمز محطته بعد الدخول.
  Future<void> _open(AccountType type, {bool asDriver = false}) async {
    // ضغطتان سريعتان لا تفتحان صفحتين.
    if (_opening) return;
    _opening = true;
    HapticFeedback.selectionClick();
    // كل محاولة تبدأ نظيفة: لا خطأ من محاولة أو مستخدم سابق.
    ref.invalidate(emailAuthControllerProvider);
    try {
      await ref.read(accountTypeProvider.notifier).select(type);
      await ref.read(driverSignupIntentProvider.notifier).set(asDriver);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const EmailLoginScreen()),
      );
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      hero: const AuthLogo(size: 92),
      centerHeader: true,
      title: 'أهلاً بك في غيث',
      subtitle: 'كيف بتستخدم التطبيق؟',
      children: [
        for (final type in AccountType.values) ...[
          _AccountTypeCard(
            title: type.title,
            description: type.description,
            icon: type == AccountType.stationOwner
                ? Icons.storefront_rounded
                : Icons.person_rounded,
            onTap: () => _open(type),
          ),
          const SizedBox(height: 12),
        ],
        _AccountTypeCard(
          title: 'مندوب توصيل',
          description: 'عندك رمز من محطتك؟ ادخل فيه ووصّل الطلبات المسندة إليك.',
          icon: Icons.delivery_dining_rounded,
          onTap: () => _open(AccountType.customer, asDriver: true),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _AccountTypeCard extends StatelessWidget {
  const _AccountTypeCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String description;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadius.card,
          boxShadow: AppShadows.md,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: AppRadius.card,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: AppColors.water50,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      icon,
                      size: 27,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          description,
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.55,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Icon(
                    Icons.chevron_left_rounded,
                    size: 26,
                    color: AppColors.textTertiary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
