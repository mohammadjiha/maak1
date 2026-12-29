import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_errors.dart';
import '../../account_type/application/account_type_providers.dart';
import '../../account_type/domain/account_type.dart';
import '../../legal/legal_screen.dart';
import '../application/phone_auth_controller.dart';
import '../domain/auth_mode.dart';
import 'email_login_screen.dart';
import 'otp_screen.dart';
import 'widgets/account_type_badge.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/phone_field.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.mode = AuthMode.auto});

  final AuthMode mode;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _phoneController = TextEditingController();
  Country _country = supportedCountries.first;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    // الحالة مشتركة بين الشاشات، فقد يبقى خطأ محاولة سابقة معروضاً هنا.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(phoneAuthControllerProvider.notifier).clearError();
    });
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final input = _phoneController.text;
    final error = validatePhone(_country, input);
    setState(() => _validationError = error);
    if (error != null) return;

    FocusScope.of(context).unfocus();
    final sent = await ref
        .read(phoneAuthControllerProvider.notifier)
        .sendOtp(toE164(_country, input), mode: widget.mode);

    if (!mounted || !sent) return;
    // أندرويد قد يتحقق من الرقم فوراً دون رسالة: الدخول تم، لا رمز لإدخاله.
    if (ref.read(phoneAuthControllerProvider).value?.verified ?? false) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const OtpScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(phoneAuthControllerProvider);
    final isLoading = state.isLoading;
    final isSignUp = widget.mode == AuthMode.signUp;
    final isAuto = widget.mode == AuthMode.auto;
    final accountType = ref.watch(accountTypeProvider);

    return AuthScaffold(
      onBack: Navigator.of(context).canPop()
          ? () => Navigator.of(context).pop()
          : null,
      trailing: const AccountTypeBadge(),
      hero: const AuthBadge(icon: Icons.smartphone_rounded),
      title: isSignUp
          ? 'إنشاء حساب جديد'
          : switch (accountType) {
              AccountType.customer => 'دخول العميل',
              AccountType.stationOwner => 'دخول صاحب المحطة',
              null => 'تسجيل الدخول',
            },
      subtitle: 'أدخل رقم هاتفك وبنرسلك رمز تحقق برسالة نصية.',
      children: [
        const Text(
          'رقم الهاتف',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        PhoneField(
          controller: _phoneController,
          country: _country,
          onCountryChanged: (value) => setState(() => _country = value),
          errorText: _validationError ??
              (state.hasError ? friendlyError(state.error) : null),
          onSubmitted: _submit,
        ),
        const SizedBox(height: 20),
        LoadingButton(
          label: 'إرسال رمز التحقق',
          loading: isLoading,
          onPressed: _submit,
        ),
        // إنشاء الحساب داخل خانة الرقم نفسها: نفس الرمز يثبت الرقم، ثم
        // «أكمل بياناتك». الرقم المسجّل يدخل حسابه ولا يُنشأ له حساب ثانٍ.
        if (isAuto) ...[
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'ليس لديك حساب؟',
                style: TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textSecondary,
                ),
              ),
              TextButton(
                onPressed: isLoading ? null : _submit,
                child: const Text('إنشاء حساب بهذا الرقم'),
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        const _OrDivider(),
        const SizedBox(height: 14),
        // «نسيت كلمة المرور» تخصّ البريد فقط (الهاتف بلا كلمة سر)،
        // وموجودة في شاشة البريد.
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => EmailLoginScreen(
                mode: isAuto ? AuthMode.signIn : widget.mode,
              ),
            ),
          ),
          icon: const Icon(Icons.alternate_email_rounded, size: 19),
          label: Text(
            isSignUp
                    ? 'إنشاء حساب بالبريد الإلكتروني'
                    : 'الدخول بالبريد الإلكتروني',
          ),
        ),
        if (!isAuto) ...[
          const SizedBox(height: 4),
          _ModeSwitch(
            isSignUp: isSignUp,
            onSwitch: () => Navigator.of(context).pushReplacement(
              MaterialPageRoute(
                builder: (_) => LoginScreen(
                  // إنشاء الحساب بالهاتف عبر المسار الموحّد: فحص الفهرس في
                  // signUp يرفض رقماً حُذف حسابه، والدخول يقول «لا حساب»،
                  // فيعلق صاحبه بينهما.
                  mode: isSignUp ? AuthMode.signIn : AuthMode.auto,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        const _TermsText(),
      ],
    );
  }
}

/// فاصل «أو» بين طريقتي الدخول.
class _OrDivider extends StatelessWidget {
  const _OrDivider();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Expanded(child: Divider()),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            'أو',
            style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
          ),
        ),
        Expanded(child: Divider()),
      ],
    );
  }
}

/// ينقل المستخدم بين "إنشاء حساب" و"تسجيل الدخول" دون رجوع متكرر.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.isSignUp, required this.onSwitch});

  final bool isSignUp;
  final VoidCallback onSwitch;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          isSignUp ? 'لديك حساب بالفعل؟' : 'ليس لديك حساب؟',
          style: const TextStyle(
            fontSize: 13.5,
            color: AppColors.textSecondary,
          ),
        ),
        TextButton(
          onPressed: onSwitch,
          child: Text(isSignUp ? 'تسجيل الدخول' : 'إنشاء حساب'),
        ),
      ],
    );
  }
}

class _TermsText extends StatelessWidget {
  const _TermsText();

  @override
  Widget build(BuildContext context) {
    const linkStyle = TextStyle(
      fontSize: 12.5,
      color: AppColors.primary,
      fontWeight: FontWeight.w600,
    );

    void openLegal(Widget screen) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    }

    return Text.rich(
      TextSpan(
        style: const TextStyle(
          fontSize: 12.5,
          color: AppColors.textSecondary,
          height: 1.7,
        ),
        children: [
          const TextSpan(text: 'بمتابعتك، أنت توافق على '),
          TextSpan(
            text: 'شروط الاستخدام',
            style: linkStyle,
            recognizer: TapGestureRecognizer()
              ..onTap = () => openLegal(LegalScreen.terms()),
          ),
          const TextSpan(text: ' و '),
          TextSpan(
            text: 'سياسة الخصوصية',
            style: linkStyle,
            recognizer: TapGestureRecognizer()
              ..onTap = () => openLegal(LegalScreen.privacy()),
          ),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}
