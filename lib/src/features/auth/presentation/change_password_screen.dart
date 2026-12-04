import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/app_snack.dart';
import '../application/email_auth_controller.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/auth_text_field.dart';

/// تغيير كلمة المرور لحساب البريد. الحساب واحد في Firebase لكل الواجهات
/// (عميل، صاحب محطة، لوحة المشرف)، فالجديدة تعمل فيها كلها والقديمة تُرفض.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;
  String? _currentError;
  String? _nextError;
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
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final current = _current.text;
    final next = _next.text;
    setState(() {
      _currentError = current.isEmpty ? 'أدخل كلمة المرور الحالية.' : null;
      _nextError = next.length < 6
          ? 'كلمة المرور 6 أحرف على الأقل.'
          : next == current
              ? 'اختر كلمة مرور مختلفة عن الحالية.'
              : null;
      _confirmError =
          _confirm.text != next ? 'كلمتا المرور غير متطابقتين.' : null;
    });
    if (_currentError != null || _nextError != null || _confirmError != null) {
      return;
    }
    FocusScope.of(context).unfocus();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final ok = await ref
        .read(emailAuthControllerProvider.notifier)
        .changePassword(currentPassword: current, newPassword: next);
    if (!mounted || !ok) return;
    showAppSnackOn(
      messenger,
      'تم تغيير كلمة المرور. استخدم الجديدة في كل مرة تدخل فيها.',
      type: SnackType.success,
    );
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(emailAuthControllerProvider);
    return AuthScaffold(
      onBack: () => Navigator.of(context).pop(),
      hero: const AuthBadge(icon: Icons.password_rounded),
      title: 'تغيير كلمة المرور',
      subtitle: 'بعد التغيير تُسجَّل أجهزتك الأخرى خروجاً، وتدخل بالكلمة '
          'الجديدة من أي واجهة.',
      children: [
        AuthTextField(
          label: 'كلمة المرور الحالية',
          controller: _current,
          obscure: _obscure,
          onToggleObscure: () => setState(() => _obscure = !_obscure),
          autofillHints: const [AutofillHints.password],
          errorText: _currentError,
          prefixIcon: Icons.lock_outline_rounded,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 16),
        AuthTextField(
          label: 'كلمة المرور الجديدة',
          controller: _next,
          obscure: _obscure,
          autofillHints: const [AutofillHints.newPassword],
          errorText: _nextError,
          helperText: '6 أحرف على الأقل',
          prefixIcon: Icons.lock_reset_rounded,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 16),
        AuthTextField(
          label: 'تأكيد كلمة المرور الجديدة',
          controller: _confirm,
          obscure: _obscure,
          errorText: _confirmError,
          prefixIcon: Icons.lock_reset_rounded,
          onSubmitted: _submit,
        ),
        if (state.hasError) ...[
          const SizedBox(height: 12),
          AuthErrorBanner(message: '${state.error}'),
        ],
        const SizedBox(height: 22),
        LoadingButton(
          label: 'حفظ كلمة المرور',
          loading: state.isLoading,
          onPressed: _submit,
        ),
      ],
    );
  }
}
