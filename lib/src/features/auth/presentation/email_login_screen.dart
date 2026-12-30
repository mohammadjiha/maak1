import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../account_type/application/account_type_providers.dart';
import '../../account_type/domain/account_type.dart';
import '../../drivers/application/driver_signup_intent.dart';
import '../../legal/legal_screen.dart';
import '../application/auth_providers.dart';
import '../application/email_auth_controller.dart';
import '../application/remember_me.dart';
import '../domain/auth_failure.dart';
import 'forgot_password_screen.dart';
import '../domain/auth_mode.dart';
import 'widgets/account_type_badge.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/auth_text_field.dart';

class EmailLoginScreen extends ConsumerStatefulWidget {
  const EmailLoginScreen({
    super.key,
    this.mode = AuthMode.signIn,
    this.initialEmail = '',
  });

  final AuthMode mode;
  final String initialEmail;

  @override
  ConsumerState<EmailLoginScreen> createState() => _EmailLoginScreenState();
}

class _EmailLoginScreenState extends ConsumerState<EmailLoginScreen> {
  // البريد المحفوظ بـ«تذكرني» (لا كلمة المرور: تلك يملؤها مدير كلمات
  // المرور في النظام إن حفظها المستخدم).
  late final _emailController = TextEditingController(
    text: widget.initialEmail.isNotEmpty || _isSignUp
        ? widget.initialEmail
        : ref.read(rememberMeProvider).rememberedEmail,
  );
  late bool _remember = ref.read(rememberMeProvider).enabled;
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscure = true;
  String? _emailError;
  String? _passwordError;
  String? _confirmError;

  bool get _isSignUp => widget.mode == AuthMode.signUp;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(emailAuthControllerProvider.notifier).clearError();
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  bool _emailTaken(Object? error) =>
      error is AuthFailure && error.isEmailAlreadyInUse;

  /// ينتقل لوضع الدخول مع الاحتفاظ بالبريد المُدخل.
  void _switchToSignIn() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => EmailLoginScreen(
          mode: AuthMode.signIn,
          initialEmail: _emailController.text.trim(),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final emailError = validateEmail(_emailController.text);
    final password = _passwordController.text;
    final passwordError = password.isEmpty
        ? 'أدخل كلمة المرور.'
        : password.length < 6
            ? 'كلمة المرور 6 أحرف على الأقل.'
            : null;

    final confirmError = _isSignUp && _confirmController.text != password
        ? 'كلمتا المرور غير متطابقتين.'
        : null;

    setState(() {
      _emailError = emailError;
      _passwordError = passwordError;
      _confirmError = confirmError;
    });
    if (emailError != null || passwordError != null || confirmError != null) {
      return;
    }

    FocusScope.of(context).unfocus();
    final controller = ref.read(emailAuthControllerProvider.notifier);
    final email = _emailController.text.trim();
    final ok = _isSignUp
        ? await controller.register(email: email, password: password)
        : await controller.signIn(email: email, password: password);

    if (!ok) return;
    // يعرض النظام حفظ البريد وكلمة المرور في مدير كلمات المرور (Google
    // Password Manager / iCloud Keychain) — هو المخزن الآمن لها، لا التطبيق.
    TextInput.finishAutofillContext();
    final uid = ref.read(authRepositoryProvider).currentUserId;
    if (uid != null) {
      await ref.read(rememberMeProvider).onSignedIn(
            uid: uid,
            email: email,
            remember: _isSignUp || _remember,
          );
    }
    if (!mounted) return;
    // تغيّر حالة المصادقة ينقل المستخدم تلقائياً للخطوة التالية.
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(emailAuthControllerProvider);
    final accountType = ref.watch(accountTypeProvider);
    final asDriver = accountType == AccountType.customer &&
        ref.watch(driverSignupIntentProvider);

    return AuthScaffold(
      onBack: () => Navigator.of(context).pop(),
      trailing: const AccountTypeBadge(),
      hero: const AuthBadge(icon: Icons.alternate_email_rounded),
      title: switch (accountType) {
        AccountType.customer when asDriver =>
          _isSignUp ? 'حساب مندوب جديد' : 'دخول المندوب',
        AccountType.customer =>
          _isSignUp ? 'حساب عميل جديد' : 'دخول العميل',
        AccountType.stationOwner =>
          _isSignUp ? 'حساب محطة جديد' : 'دخول صاحب المحطة',
        null => _isSignUp ? 'إنشاء حساب' : 'تسجيل الدخول',
      },
      subtitle: asDriver
          ? 'حسابك أنت ببريدك، وبعد الدخول تكتب رمز الدعوة من محطتك مرة واحدة.'
          : _isSignUp
          ? 'اختر بريداً وكلمة مرور لإنشاء حسابك.'
          : 'أدخل بريدك وكلمة المرور للمتابعة.',
      children: [
        AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthTextField(
                label: 'البريد الإلكتروني',
                hint: 'name@example.com',
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                errorText: _emailError,
                prefixIcon: Icons.mail_outline_rounded,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 16),
              AuthTextField(
                label: 'كلمة المرور',
                controller: _passwordController,
                obscure: _obscure,
                onToggleObscure: () => setState(() => _obscure = !_obscure),
                autofillHints: [
                  _isSignUp ? AutofillHints.newPassword : AutofillHints.password,
                ],
                errorText: _passwordError,
                prefixIcon: Icons.lock_outline_rounded,
                helperText: _isSignUp ? '6 أحرف على الأقل' : null,
                textInputAction:
                    _isSignUp ? TextInputAction.next : TextInputAction.done,
                onSubmitted: _isSignUp ? null : _submit,
              ),
              if (_isSignUp) ...[
                const SizedBox(height: 16),
                AuthTextField(
                  label: 'تأكيد كلمة المرور',
                  controller: _confirmController,
                  obscure: _obscure,
                  errorText: _confirmError,
                  prefixIcon: Icons.lock_outline_rounded,
                  onSubmitted: _submit,
                ),
              ],
            ],
          ),
        ),
        if (!_isSignUp)
          Row(
            children: [
              Expanded(
                child: _RememberMeToggle(
                  value: _remember,
                  onChanged: (v) => setState(() => _remember = v),
                ),
              ),
              TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ForgotPasswordScreen(
                    initialEmail: _emailController.text.trim(),
                  ),
                ),
              ),
              child: const Text('نسيت كلمة المرور؟'),
            ),
            ],
          ),
        if (state.hasError) ...[
          const SizedBox(height: 8),
          AuthErrorBanner(
            message: '${state.error}',
            // البريد مستخدم مسبقاً: نقدّم الإجراء المنطقي مباشرة
            // بدل ترك المستخدم يبحث عن رابط تسجيل الدخول.
            actionLabel:
                _emailTaken(state.error) ? 'تسجيل الدخول بهذا البريد' : null,
            onAction: _emailTaken(state.error) ? _switchToSignIn : null,
          ),
        ],
        const SizedBox(height: 22),
        LoadingButton(
          label: _isSignUp ? 'إنشاء الحساب' : 'تسجيل الدخول',
          loading: state.isLoading,
          onPressed: _submit,
        ),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              _isSignUp ? 'لديك حساب بالفعل؟' : 'ليس لديك حساب؟',
              style: const TextStyle(
                fontSize: 13.5,
                color: AppColors.textSecondary,
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute(
                  builder: (_) => EmailLoginScreen(
                    mode: _isSignUp ? AuthMode.signIn : AuthMode.signUp,
                  ),
                ),
              ),
              child: Text(_isSignUp ? 'تسجيل الدخول' : 'إنشاء حساب'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const _TermsText(),
      ],
    );
  }
}

/// «تذكرني»: يبقى الحساب مسجّلاً بعد إغلاق التطبيق ويُحفظ البريد.
class _RememberMeToggle extends StatelessWidget {
  const _RememberMeToggle({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        key: const ValueKey('remember-me'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => onChanged(!value),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(
              value: value,
              onChanged: (v) => onChanged(v ?? false),
              visualDensity: VisualDensity.compact,
            ),
            const Flexible(
              child: Text(
                'تذكرني',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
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
