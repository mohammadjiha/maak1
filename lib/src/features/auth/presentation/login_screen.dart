import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../legal/legal_screen.dart';
import '../application/phone_auth_controller.dart';
import '../domain/auth_mode.dart';
import 'email_login_screen.dart';
import 'forgot_password_screen.dart';
import 'otp_screen.dart';
import 'widgets/phone_field.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.mode = AuthMode.signIn});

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
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const OtpScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(phoneAuthControllerProvider);
    final isLoading = state.isLoading;
    final isSignUp = widget.mode == AuthMode.signUp;

    return Scaffold(
      body: SafeArea(
        child: ResponsiveCenter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: context.pagePadding),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTopBar(
                    onBack: Navigator.of(context).canPop()
                        ? () => Navigator.of(context).pop()
                        : null,
                  ),
                  SizedBox(height: context.scale(24)),
                  Center(
                    child: Image.asset(
                      'assets/images/logo.png',
                      width: context.scale(110),
                      height: context.scale(110),
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stack) => Icon(
                        Icons.water_drop,
                        size: context.scale(90),
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  SizedBox(height: context.scale(20)),
                  Text(
                    isSignUp ? 'إنشاء حساب جديد' : 'تسجيل الدخول',
                    style: TextStyle(
                      fontSize: context.scale(28),
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: context.scale(8)),
                  Text(
                    isSignUp
                        ? 'أدخل رقم هاتفك وسنرسل لك رمز تحقق لتفعيل حسابك.'
                        : 'أدخل رقم هاتفك لإرسال رمز التحقق.',
                    style: TextStyle(
                      fontSize: context.scale(15),
                      color: AppColors.textSecondary,
                    ),
                  ),
                  SizedBox(height: context.scale(32)),
                  Text(
                    'رقم الهاتف',
                    style: TextStyle(
                      fontSize: context.scale(14),
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: context.scale(8)),
                  PhoneField(
                    controller: _phoneController,
                    country: _country,
                    onCountryChanged: (value) =>
                        setState(() => _country = value),
                    errorText: _validationError ??
                        (state.hasError ? '${state.error}' : null),
                    onSubmitted: _submit,
                  ),
                  SizedBox(height: context.scale(24)),
                  ElevatedButton(
                    onPressed: isLoading ? null : _submit,
                    child: isLoading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: Colors.white,
                            ),
                          )
                        : const Text('إرسال رمز التحقق'),
                  ),
                  // الاسترجاع يسأل عن طريقة التسجيل، فالرابط مفيد هنا أيضاً
                  // لمن أنشأ حسابه بالبريد ووصل لشاشة الهاتف.
                  if (!isSignUp)
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const ForgotPasswordScreen(),
                        ),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.primary,
                      ),
                      child: const Text('نسيت كلمة المرور؟'),
                    ),
                  SizedBox(height: context.scale(8)),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => EmailLoginScreen(mode: widget.mode),
                      ),
                    ),
                    child: Text(
                      isSignUp
                          ? 'إنشاء حساب بالبريد الإلكتروني'
                          : 'الدخول بالبريد الإلكتروني',
                    ),
                  ),
                  _ModeSwitch(
                    isSignUp: isSignUp,
                    onSwitch: () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute(
                        builder: (_) => LoginScreen(
                          mode: isSignUp ? AuthMode.signIn : AuthMode.signUp,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: context.scale(8)),
                  const _TermsText(),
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
          style: TextStyle(
            fontSize: context.scale(13),
            color: AppColors.textSecondary,
          ),
        ),
        TextButton(
          onPressed: onSwitch,
          style: TextButton.styleFrom(foregroundColor: AppColors.primary),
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
    final linkStyle = TextStyle(
      fontSize: context.scale(12),
      color: AppColors.primary,
      decoration: TextDecoration.underline,
    );

    void openLegal(Widget screen) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    }

    return Text.rich(
      TextSpan(
        style: TextStyle(
          fontSize: context.scale(12),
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
