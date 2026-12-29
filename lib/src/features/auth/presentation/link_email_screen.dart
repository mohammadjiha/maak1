import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/app_snack.dart';
import '../application/email_auth_controller.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/auth_text_field.dart';

/// إضافة بريد وكلمة مرور لحساب الجوال: نفس الحساب، بطريقتي دخول.
class LinkEmailScreen extends ConsumerStatefulWidget {
  const LinkEmailScreen({super.key});

  @override
  ConsumerState<LinkEmailScreen> createState() => _LinkEmailScreenState();
}

class _LinkEmailScreenState extends ConsumerState<LinkEmailScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;
  String? _emailError;
  String? _passwordError;
  String? _confirmError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(emailAuthControllerProvider.notifier).clearError();
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (ref.read(emailAuthControllerProvider).isLoading) return;
    setState(() {
      _emailError = validateEmail(_email.text);
      _passwordError =
          _password.text.length < 6 ? 'كلمة المرور 6 أحرف على الأقل.' : null;
      _confirmError = _confirm.text != _password.text
          ? 'كلمتا المرور غير متطابقتين.'
          : null;
    });
    if (_emailError != null || _passwordError != null || _confirmError != null) {
      return;
    }
    FocusScope.of(context).unfocus();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final ok = await ref.read(emailAuthControllerProvider.notifier).linkEmail(
          email: _email.text.trim(),
          password: _password.text,
        );
    if (!mounted || !ok) return;
    showAppSnackOn(
      messenger,
      'أضفنا بريدك. افتح الرابط اللي وصلك على الإيميل لتأكيده.',
      type: SnackType.success,
    );
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(emailAuthControllerProvider);
    return AuthScaffold(
      onBack: () => Navigator.of(context).pop(),
      hero: const AuthBadge(icon: Icons.alternate_email_rounded),
      title: 'إضافة بريد إلكتروني',
      subtitle: 'بعد الإضافة تدخل برقمك أو ببريدك إلى نفس الحساب.',
      children: [
        AuthTextField(
          label: 'البريد الإلكتروني',
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          prefixIcon: Icons.alternate_email_rounded,
          errorText: _emailError,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 16),
        AuthTextField(
          label: 'كلمة المرور',
          controller: _password,
          obscure: _obscure,
          onToggleObscure: () => setState(() => _obscure = !_obscure),
          autofillHints: const [AutofillHints.newPassword],
          prefixIcon: Icons.lock_outline_rounded,
          errorText: _passwordError,
          helperText: '6 أحرف على الأقل',
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 16),
        AuthTextField(
          label: 'تأكيد كلمة المرور',
          controller: _confirm,
          obscure: _obscure,
          prefixIcon: Icons.lock_outline_rounded,
          errorText: _confirmError,
          onSubmitted: _submit,
        ),
        if (state.hasError) ...[
          const SizedBox(height: 12),
          AuthErrorBanner(message: '${state.error}'),
        ],
        const SizedBox(height: 22),
        LoadingButton(
          label: 'إضافة البريد',
          loading: state.isLoading,
          onPressed: _submit,
        ),
      ],
    );
  }
}
