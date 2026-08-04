import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/domain/auth_mode.dart';
import '../../auth/presentation/login_screen.dart';
import '../application/account_type_providers.dart';
import '../domain/account_type.dart';

class AccountTypeScreen extends ConsumerStatefulWidget {
  const AccountTypeScreen({super.key});

  @override
  ConsumerState<AccountTypeScreen> createState() => _AccountTypeScreenState();
}

class _AccountTypeScreenState extends ConsumerState<AccountTypeScreen> {
  AccountType _selected = AccountType.customer;

  Future<void> _openAuth(AuthMode mode) async {
    await ref.read(accountTypeProvider.notifier).select(_selected);
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => LoginScreen(mode: mode)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ResponsiveCenter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: context.pagePadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: context.scale(16)),
                const _BrandHeader(),
                SizedBox(height: context.scale(28)),
                Text(
                  'كيف ستستخدم ماءك؟',
                  style: TextStyle(
                    fontSize: context.scale(24),
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                SizedBox(height: context.scale(8)),
                Text(
                  'اختر نوع الحساب المناسب لك، ويمكن تغييره لاحقاً من الإعدادات.',
                  style: TextStyle(
                    fontSize: context.scale(14),
                    color: AppColors.textSecondary,
                    height: 1.7,
                  ),
                ),
                SizedBox(height: context.scale(24)),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        for (final type in AccountType.values) ...[
                          _AccountTypeCard(
                            type: type,
                            selected: _selected == type,
                            onTap: () => setState(() => _selected = type),
                          ),
                          SizedBox(height: context.scale(14)),
                        ],
                        SizedBox(height: context.scale(4)),
                        const _PromoBanner(),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: context.scale(16)),
                ElevatedButton(
                  onPressed: () => _openAuth(AuthMode.signUp),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryDark,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('متابعة'),
                ),
                SizedBox(height: context.scale(4)),
                TextButton(
                  onPressed: () => _openAuth(AuthMode.signIn),
                  style: TextButton.styleFrom(foregroundColor: AppColors.primary),
                  child: const Text('لدي حساب بالفعل'),
                ),
                SizedBox(height: context.scale(8)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader();

  @override
  Widget build(BuildContext context) {
    final size = context.scale(30);
    // أيقونة مختصرة بدل اللوجو الكامل: اللوجو يحتوي اسم التطبيق فيتكرّر النص.
    return Row(
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            Icons.water_drop,
            size: size * 0.6,
            color: Colors.white,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          'ماءك',
          style: TextStyle(
            fontSize: context.scale(20),
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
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

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: EdgeInsets.all(context.scale(18)),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primary.withValues(alpha: 0.06)
                : AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.border,
              width: selected ? 1.6 : 1.2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: context.scale(46),
                    height: context.scale(46),
                    decoration: BoxDecoration(
                      color: selected ? AppColors.primary : AppColors.cardSurface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      type.icon,
                      color: selected ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  if (selected)
                    const Icon(
                      Icons.check_circle,
                      color: AppColors.primary,
                      size: 26,
                    ),
                ],
              ),
              SizedBox(height: context.scale(14)),
              Text(
                type.title,
                style: TextStyle(
                  fontSize: context.scale(18),
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              SizedBox(height: context.scale(6)),
              Text(
                type.description,
                style: TextStyle(
                  fontSize: context.scale(13),
                  color: AppColors.textSecondary,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PromoBanner extends StatelessWidget {
  const _PromoBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: context.scale(16),
        vertical: context.scale(18),
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: const LinearGradient(
          colors: [AppColors.navy, AppColors.primaryDark],
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.groups_outlined, color: Colors.white70, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'انضم إلى آلاف المستخدمين الذين يثقون بـ"ماءك" يومياً.',
              style: TextStyle(
                color: Colors.white,
                fontSize: context.scale(13),
                height: 1.6,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
