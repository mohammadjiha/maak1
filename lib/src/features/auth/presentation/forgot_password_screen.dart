import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../application/email_auth_controller.dart';
import 'login_screen.dart';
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
                  AppTopBar(
                    onBack: () {
                      // الرجوع من نموذج البريد يعيد لاختيار الطريقة أولاً.
                      if (_method != _RecoveryMethod.undecided && !_sent) {
                        setState(() => _method = _RecoveryMethod.undecided);
                      } else {
                        Navigator.of(context).pop();
                      }
                    },
                  ),
                  SizedBox(height: context.scale(32)),
                  if (_sent)
                    ..._successContent(context)
                  else if (_method == _RecoveryMethod.undecided)
                    ..._methodChoice(context)
                  else if (_method == _RecoveryMethod.phone)
                    ..._phoneContent(context)
                  else
                    ..._formContent(context, state),
                  SizedBox(height: context.scale(24)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _methodChoice(BuildContext context) {
    return [
      Text(
        'نسيت كلمة المرور؟',
        style: TextStyle(
          fontSize: context.scale(26),
          fontWeight: FontWeight.w800,
          color: AppColors.textPrimary,
        ),
      ),
      SizedBox(height: context.scale(8)),
      Text(
        'كيف أنشأت حسابك؟ سنستخدم نفس الطريقة لاستعادة الدخول.',
        style: TextStyle(
          fontSize: context.scale(15),
          color: AppColors.textSecondary,
          height: 1.7,
        ),
      ),
      SizedBox(height: context.scale(28)),
      _MethodCard(
        icon: Icons.alternate_email,
        title: 'بالبريد الإلكتروني',
        description: 'نرسل لك رابطاً على بريدك لتعيين كلمة مرور جديدة.',
        onTap: () => setState(() => _method = _RecoveryMethod.email),
      ),
      SizedBox(height: context.scale(14)),
      _MethodCard(
        icon: Icons.phone_iphone,
        title: 'برقم الهاتف',
        description: 'ندخلك برمز تحقق يصل برسالة، دون كلمة مرور.',
        onTap: () => setState(() => _method = _RecoveryMethod.phone),
      ),
    ];
  }

  List<Widget> _phoneContent(BuildContext context) {
    return [
      const Icon(Icons.phone_iphone, size: 64, color: AppColors.primary),
      SizedBox(height: context.scale(20)),
      Text(
        'حسابك لا يحتاج كلمة مرور',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: context.scale(22),
          fontWeight: FontWeight.w800,
          color: AppColors.textPrimary,
        ),
      ),
      SizedBox(height: context.scale(12)),
      Text(
        'الحسابات المسجّلة برقم الهاتف تدخل برمز تحقق يصلك برسالة في كل مرة، '
        'فلا يوجد ما يُستعاد.',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: context.scale(15),
          color: AppColors.textSecondary,
          height: 1.7,
        ),
      ),
      SizedBox(height: context.scale(32)),
      ElevatedButton(
        onPressed: () => Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
        ),
        child: const Text('الدخول برمز التحقق'),
      ),
    ];
  }

  List<Widget> _formContent(BuildContext context, AsyncValue<void> state) {
    return [
      Text(
        'نسيت كلمة المرور؟',
        style: TextStyle(
          fontSize: context.scale(26),
          fontWeight: FontWeight.w800,
          color: AppColors.textPrimary,
        ),
      ),
      SizedBox(height: context.scale(8)),
      Text(
        'أدخل بريدك الإلكتروني وسنرسل لك رابطاً لإعادة تعيين كلمة المرور.',
        style: TextStyle(
          fontSize: context.scale(15),
          color: AppColors.textSecondary,
          height: 1.7,
        ),
      ),
      SizedBox(height: context.scale(28)),
      AuthTextField(
        label: 'البريد الإلكتروني',
        hint: 'name@example.com',
        controller: _emailController,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
        errorText: _emailError ?? (state.hasError ? '${state.error}' : null),
        onSubmitted: _submit,
      ),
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
            : const Text('إرسال رابط الاستعادة'),
      ),
    ];
  }

  List<Widget> _successContent(BuildContext context) {
    return [
      SizedBox(height: context.scale(24)),
      const Icon(
        Icons.mark_email_read_outlined,
        size: 72,
        color: AppColors.primary,
      ),
      SizedBox(height: context.scale(24)),
      Text(
        'تحقّق من بريدك',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: context.scale(24),
          fontWeight: FontWeight.w800,
          color: AppColors.textPrimary,
        ),
      ),
      SizedBox(height: context.scale(12)),
      Text(
        'أرسلنا رابط إعادة تعيين كلمة المرور إلى ${_emailController.text.trim()}. '
        'إن لم تجد الرسالة، تفقّد مجلد البريد المزعج.',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: context.scale(15),
          color: AppColors.textSecondary,
          height: 1.7,
        ),
      ),
      SizedBox(height: context.scale(32)),
      ElevatedButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('العودة لتسجيل الدخول'),
      ),
      SizedBox(height: context.scale(8)),
      TextButton(
        onPressed: () => setState(() => _sent = false),
        child: const Text('إرسال إلى بريد آخر'),
      ),
    ];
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: EdgeInsets.all(context.scale(16)),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: context.scale(44),
              height: context.scale(44),
              decoration: BoxDecoration(
                color: AppColors.cardSurface,
                borderRadius: BorderRadius.circular(12),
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
                    style: TextStyle(
                      fontSize: context.scale(16),
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: TextStyle(
                      fontSize: context.scale(12),
                      color: AppColors.textSecondary,
                      height: 1.6,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_left,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
