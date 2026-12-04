import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/app_snack.dart';
import '../application/auth_providers.dart';
import '../domain/auth_failure.dart';
import 'widgets/auth_scaffold.dart';

/// يظهر لحساب بريد لم يؤكّد صاحبه بريده: أرسلنا رابطاً، ولا يدخل التطبيق
/// قبل الضغط عليه. نفحص تلقائياً كل بضع ثوانٍ فلا يحتاج زراً بعد الرجوع.
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  static const _resendCooldown = 60;
  Timer? _poll;
  Timer? _tick;
  int _secondsLeft = _resendCooldown;
  bool _checking = false;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _startCooldown();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _check());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  void _startCooldown() {
    _tick?.cancel();
    setState(() => _secondsLeft = _resendCooldown);
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) t.cancel();
    });
  }

  Future<void> _check({bool manual = false}) async {
    if (_checking) return;
    if (manual) setState(() => _checking = true);
    try {
      final verified =
          await ref.read(authRepositoryProvider).reloadEmailVerified();
      if (!mounted) return;
      if (verified) {
        ref.invalidate(needsEmailVerificationProvider);
      } else if (manual) {
        setState(() => _error = 'لسا ما أكّدت بريدك. افتح الرابط من الرسالة.');
      }
    } on AuthFailure catch (e) {
      if (mounted && manual) setState(() => _error = e.message);
    } finally {
      if (mounted && manual) setState(() => _checking = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).sendEmailVerification();
      if (!mounted) return;
      showAppSnack(context, 'أرسلنا رابطاً جديداً', type: SnackType.success);
      _startCooldown();
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(authRepositoryProvider).currentUserEmail ?? '';
    return AuthScaffold(
      centerHeader: true,
      hero: const AuthBadge(icon: Icons.mark_email_unread_outlined),
      title: 'أكّد بريدك الإلكتروني',
      subtitle: 'أرسلنا رابط تأكيد إلى $email. افتح الرسالة واضغط الرابط، '
          'وبعدها ارجع هنا. إن لم تجدها تفقّد البريد المزعج.',
      children: [
        if (_error != null) ...[
          AuthErrorBanner(message: _error!),
          const SizedBox(height: 12),
        ],
        LoadingButton(
          label: 'أكّدت بريدي',
          loading: _checking,
          onPressed: () => _check(manual: true),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _sending || _secondsLeft > 0 ? null : _resend,
          child: Text(_secondsLeft > 0
              ? 'إعادة إرسال الرابط بعد $_secondsLeft ث'
              : 'إعادة إرسال الرابط'),
        ),
        TextButton(
          onPressed: () => ref.read(authRepositoryProvider).signOut(),
          child: const Text('تسجيل الخروج واستخدام بريد آخر'),
        ),
      ],
    );
  }
}
