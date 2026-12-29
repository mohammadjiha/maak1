import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/email_auth_controller.dart';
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

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  late final _emailController = TextEditingController(text: widget.initialEmail);
  String? _emailError;
  bool _sent = false;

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

  void _back() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(emailAuthControllerProvider);

    return _sent ? _success() : _formContent(state);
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
