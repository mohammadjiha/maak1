import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/ui/ds.dart';
import '../application/email_auth_controller.dart';
import '../application/phone_auth_controller.dart';
import '../domain/auth_mode.dart';
import 'login_screen.dart';
import 'widgets/account_type_badge.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/auth_text_field.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail = ''});

  final String initialEmail;

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

/// طريقة الاسترجاع تتبع طريقة التسجيل: من سجّل بالبريد لديه كلمة مرور
/// تُستعاد برابط، ومن سجّل بالهاتف لا يملك كلمة مرور أصلاً فدخوله برمز التحقق.
enum _RecoveryMethod { undecided, email, phone }

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  late final _emailController = TextEditingController(text: widget.initialEmail);
  String? _emailError;
  bool _sent = false;
  _RecoveryMethod _method = _RecoveryMethod.undecided;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final error = validateEmail(_emailController.text);
    setState(() => _emailError = error);
    if (error != null) return;

    FocusScope.of(context).unfocus();
    final ok = await ref
        .read(emailAuthControllerProvider.notifier)
        .sendPasswordReset(_emailController.text.trim());

    if (!mounted || !ok) return;
    setState(() => _sent = true);
  }

  void _back() {
    // الرجوع من نموذج البريد يعيد لاختيار الطريقة أولاً.
    if (_method != _RecoveryMethod.undecided && !_sent) {
      setState(() => _method = _RecoveryMethod.undecided);
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(emailAuthControllerProvider);

    // زر الرجوع في النظام يتبع نفس منطق زر الشاشة.
    return PopScope(
      canPop: _method == _RecoveryMethod.undecided || _sent,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: _sent
          ? _success()
          : switch (_method) {
              _RecoveryMethod.undecided => _methodChoice(),
              _RecoveryMethod.phone => _phoneContent(),
              _RecoveryMethod.email => _formContent(state),
            },
    );
  }

  Widget _methodChoice() {
    return AuthScaffold(
      onBack: _back,
      trailing: const AccountTypeBadge(),
      hero: const AuthBadge(icon: Icons.lock_reset_rounded),
      title: 'نسيت كلمة المرور؟',
      subtitle: 'كيف أنشأت حسابك؟ سنستخدم نفس الطريقة لاستعادة الدخول.',
      children: [
        _MethodCard(
          icon: Icons.alternate_email_rounded,
          title: 'بالبريد الإلكتروني',
          description: 'نرسل لك رابطاً على بريدك لتعيين كلمة مرور جديدة.',
          onTap: () => setState(() => _method = _RecoveryMethod.email),
        ),
        const SizedBox(height: 12),
        _MethodCard(
          icon: Icons.smartphone_rounded,
          title: 'برقم الهاتف',
          description: 'ندخلك برمز تحقق يصل برسالة، دون كلمة مرور.',
          onTap: () => setState(() => _method = _RecoveryMethod.phone),
        ),
      ],
    );
  }

  Widget _phoneContent() {
    return AuthScaffold(
      onBack: _back,
      trailing: const AccountTypeBadge(),
      centerHeader: true,
      hero: const AuthBadge(icon: Icons.smartphone_rounded),
      title: 'حسابك لا يحتاج كلمة مرور',
      subtitle: 'الحسابات المسجّلة برقم الهاتف تدخل برمز تحقق يصلك برسالة في '
          'كل مرة، فلا يوجد ما يُستعاد. أدخل رقمك وبندخّلك على حسابك كما هو، '
          'عميلاً كان أو صاحب محطة.',
      children: [
        ElevatedButton(
          // وضع «الدخول» لا «المتابعة»: الاستعادة لا تنشئ حساباً جديداً.
          // الرقم غير المسجّل يُرفض بعد الرمز ويُحذف ما أنشأه Firebase له.
          onPressed: () {
            ref.read(phoneAuthControllerProvider.notifier).reset();
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(
                builder: (_) => const LoginScreen(mode: AuthMode.signIn),
              ),
            );
          },
          child: const Text('الدخول برمز التحقق'),
        ),
      ],
    );
  }

  Widget _formContent(AsyncValue<void> state) {
    return AuthScaffold(
      onBack: _back,
      trailing: const AccountTypeBadge(),
      hero: const AuthBadge(icon: Icons.lock_reset_rounded),
      title: 'نسيت كلمة المرور؟',
      subtitle:
          'أدخل بريدك الإلكتروني وسنرسل لك رابطاً لإعادة تعيين كلمة المرور.',
      children: [
        AuthTextField(
          label: 'البريد الإلكتروني',
          hint: 'name@example.com',
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          prefixIcon: Icons.mail_outline_rounded,
          errorText: _emailError ?? (state.hasError ? '${state.error}' : null),
          onSubmitted: _submit,
        ),
        const SizedBox(height: 22),
        LoadingButton(
          label: 'إرسال رابط الاستعادة',
          loading: state.isLoading,
          onPressed: _submit,
        ),
      ],
    );
  }

  Widget _success() {
    return AuthScaffold(
      onBack: _back,
      trailing: const AccountTypeBadge(),
      centerHeader: true,
      hero: const AuthBadge(icon: Icons.mark_email_read_outlined),
      title: 'تحقّق من بريدك',
      // نفس الرد سواء كان البريد مسجّلاً أم لا، فلا تكشف الشاشة الحسابات.
      subtitle:
          'إذا كان ${_emailController.text.trim()} مسجّلاً لدينا بكلمة مرور، '
          'يصلك عليه رابط لتعيين كلمة مرور جديدة. إن لم تجد الرسالة، تفقّد '
          'مجلد البريد المزعج.',
      children: [
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('العودة لتسجيل الدخول'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => setState(() => _sent = false),
          child: const Text('إرسال إلى بريد آخر'),
        ),
      ],
    );
  }
}

/// بطاقة اختيار طريقة الاسترجاع.
class _MethodCard extends StatelessWidget {
  const _MethodCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.water50,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: AppColors.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    height: 1.55,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_left_rounded,
              color: AppColors.textTertiary),
        ],
      ),
    );
  }
}
