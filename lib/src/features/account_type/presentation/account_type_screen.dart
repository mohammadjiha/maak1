import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../auth/application/email_auth_controller.dart';
import '../../auth/application/phone_auth_controller.dart';
import '../../auth/domain/auth_mode.dart';
import '../../auth/presentation/login_screen.dart';
import '../../auth/presentation/widgets/auth_scaffold.dart';
import '../application/account_type_providers.dart';
import '../domain/account_type.dart';

/// أول شاشة لغير المسجّل: يختار عميل أو صاحب محطة ثم «متابعة» برقمه.
class AccountTypeScreen extends ConsumerStatefulWidget {
  const AccountTypeScreen({super.key});

  @override
  ConsumerState<AccountTypeScreen> createState() => _AccountTypeScreenState();
}

class _AccountTypeScreenState extends ConsumerState<AccountTypeScreen> {
  AccountType _selected = AccountType.customer;

  Future<void> _openAuth(AuthMode mode) async {
    // كل محاولة تبدأ نظيفة: لا رقم ولا رمز ولا خطأ من محاولة أو مستخدم سابق.
    ref.read(phoneAuthControllerProvider.notifier).reset();
    ref.invalidate(emailAuthControllerProvider);
    await ref.read(accountTypeProvider.notifier).select(_selected);
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => LoginScreen(mode: mode)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      hero: const AuthLogo(size: 92),
      centerHeader: true,
      title: 'أهلاً بك في غيث',
      subtitle: 'كيف بتستخدم التطبيق؟ اختر نوع حسابك لنجهّز لك الواجهة المناسبة.',
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ElevatedButton(
            // الوضع التلقائي: الرقم المسجّل يدخل حسابه والجديد ينشئ حساباً.
            onPressed: () => _openAuth(AuthMode.auto),
            child: const Text('متابعة'),
          ),
          const SizedBox(height: 10),
          const Text(
            'عندك حساب؟ كمّل برقمك وبندخّلك عليه مباشرة.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
        ],
      ),
      children: [
        for (final type in AccountType.values) ...[
          _AccountTypeCard(
            type: type,
            selected: _selected == type,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _selected = type);
            },
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _AccountTypeCard extends StatelessWidget {
  const _AccountTypeCard({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final AccountType type;
  final bool selected;
  final VoidCallback onTap;

  IconData get _icon => type == AccountType.stationOwner
      ? Icons.storefront_rounded
      : Icons.person_rounded;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: selected ? AppColors.water50 : AppColors.surface,
          borderRadius: AppRadius.card,
          border: Border.all(
            color: selected ? AppColors.primary : Colors.transparent,
            width: 1.6,
          ),
          boxShadow: selected ? null : AppShadows.md,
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
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      gradient: selected ? AppGradients.hero : null,
                      color: selected ? null : AppColors.water50,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      _icon,
                      size: 27,
                      color: selected ? Colors.white : AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          type.title,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          type.description,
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
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder: (c, a) =>
                        ScaleTransition(scale: a, child: c),
                    child: Icon(
                      selected
                          ? Icons.check_circle_rounded
                          : Icons.circle_outlined,
                      key: ValueKey(selected),
                      size: 26,
                      color:
                          selected ? AppColors.primary : AppColors.dotInactive,
                    ),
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
