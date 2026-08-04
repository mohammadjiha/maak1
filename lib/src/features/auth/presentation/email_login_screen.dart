import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../application/email_auth_controller.dart';
import '../domain/auth_failure.dart';
import 'forgot_password_screen.dart';
import '../domain/auth_mode.dart';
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
  late final _emailController = TextEditingController(text: widget.initialEmail);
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

    if (!mounted || !ok) return;
    // تغيّر حالة المصادقة ينقل المستخدم تلقائياً للخطوة التالية.
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(emailAuthControllerProvider);

    return Scaffold(
      body: SafeArea(
        child: ResponsiveCenter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: context.pagePadding),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTopBar(onBack: () => Navigator.of(context).pop()),
                  SizedBox(height: context.scale(32)),
                  Text(
                    _isSignUp
                        ? 'إنشاء حساب بالبريد'
                        : 'الدخول بالبريد الإلكتروني',
                    style: TextStyle(
                      fontSize: context.scale(26),
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: context.scale(8)),
                  Text(
                    _isSignUp
                        ? 'اختر بريداً وكلمة مرور لإنشاء حسابك.'
                        : 'أدخل بريدك وكلمة المرور للمتابعة.',
                    style: TextStyle(
                      fontSize: context.scale(15),
                      color: AppColors.textSecondary,
                    ),
                  ),
                  SizedBox(height: context.scale(28)),
                  AuthTextField(
                    label: 'البريد الإلكتروني',
                    hint: 'name@example.com',
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    errorText: _emailError,
                  ),
                  SizedBox(height: context.scale(16)),
                  AuthTextField(
                    label: 'كلمة المرور',
                    controller: _passwordController,
                    obscure: _obscure,
                    onToggleObscure: () => setState(() => _obscure = !_obscure),
                    autofillHints: [
                      _isSignUp
                          ? AutofillHints.newPassword
                          : AutofillHints.password,
                    ],
                    errorText: _passwordError,
                    onSubmitted: _isSignUp ? null : _submit,
                  ),
                  if (_isSignUp) ...[
                    SizedBox(height: context.scale(16)),
                    AuthTextField(
                      label: 'تأكيد كلمة المرور',
                      controller: _confirmController,
                      obscure: _obscure,
                      errorText: _confirmError,
                      onSubmitted: _submit,
                    ),
                  ],
                  if (!_isSignUp)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ForgotPasswordScreen(
                            initialEmail: _emailController.text.trim(),
                          ),
                        ),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.primary,
                      ),
                      child: const Text('نسيت كلمة المرور؟'),
                    ),
                  ),
                  if (state.hasError) ...[
                    SizedBox(height: context.scale(8)),
                    _ErrorBanner(
                      message: '${state.error}',
                      // البريد مستخدم مسبقاً: نقدّم الإجراء المنطقي مباشرة
                      // بدل ترك المستخدم يبحث عن رابط تسجيل الدخول.
                      action: _emailTaken(state.error)
                          ? _ErrorAction(
                              label: 'تسجيل الدخول بهذا البريد',
                              onPressed: _switchToSignIn,
                            )
                          : null,
                    ),
                  ],
                  SizedBox(height: context.scale(24)),
                  ElevatedButton(
                    onPressed: state.isLoading ? null : _submit,
                    child: state.isLoading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: Colors.white,
                            ),
                          )
                        : Text(_isSignUp ? 'إنشاء الحساب' : 'تسجيل الدخول'),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _isSignUp ? 'لديك حساب بالفعل؟' : 'ليس لديك حساب؟',
                        style: TextStyle(
                          fontSize: context.scale(13),
                          color: AppColors.textSecondary,
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => EmailLoginScreen(
                              mode: _isSignUp
                                  ? AuthMode.signIn
                                  : AuthMode.signUp,
                            ),
                          ),
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.primary,
                        ),
                        child: Text(_isSignUp ? 'تسجيل الدخول' : 'إنشاء حساب'),
                      ),
                    ],
                  ),
                  SizedBox(height: context.scale(24)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorAction {
  const _ErrorAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, this.action});

  final String message;
  final _ErrorAction? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.error_outline, size: 18, color: Colors.red.shade600),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(color: Colors.red.shade700, fontSize: 13),
                ),
              ),
            ],
          ),
          if (action != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: action!.onPressed,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(action!.label),
              ),
            ),
        ],
      ),
    );
  }
}
