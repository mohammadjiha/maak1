import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../../profile/application/profile_providers.dart';
import '../application/phone_auth_controller.dart';
import '../domain/auth_failure.dart';
import '../domain/auth_mode.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/otp_input.dart';

const _resendCooldown = Duration(seconds: 60);

class OtpScreen extends ConsumerStatefulWidget {
  const OtpScreen({super.key});

  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen> {
  final _otpKey = GlobalKey<OtpInputState>();
  String _code = '';
  Timer? _timer;
  int _secondsLeft = _resendCooldown.inSeconds;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _secondsLeft = _resendCooldown.inSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) timer.cancel();
    });
  }

  String get _formattedCountdown {
    final minutes = (_secondsLeft ~/ 60).toString().padLeft(2, '0');
    final seconds = (_secondsLeft % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Future<void> _verify() async {
    if (_code.length != 6) return;
    FocusScope.of(context).unfocus();
    final ok = await ref
        .read(phoneAuthControllerProvider.notifier)
        .verifyOtp(_code);

    if (!mounted || ok) return;
    _otpKey.currentState?.clear();
    setState(() => _code = '');
  }

  Future<void> _resend() async {
    final sent = await ref.read(phoneAuthControllerProvider.notifier).resendOtp();
    if (!mounted) return;
    if (sent) {
      _otpKey.currentState?.clear();
      setState(() => _code = '');
      _startCountdown();
      showAppSnack(context, 'تم إرسال رمز جديد.', type: SnackType.success);
    }
  }

  /// رقم التسجيل الجديد له حساب: ندخله إليه بدل إنشاء حساب ثانٍ.
  Future<void> _openLinkedAccount() async {
    final messenger = ScaffoldMessenger.of(context);
    final opened = await ref
        .read(phoneAuthControllerProvider.notifier)
        .openLinkedAccount();
    if (opened == null) return;
    showAppSnackOn(
      messenger,
      opened
          ? 'دخلت إلى حسابك. لإضافة بريدك إليه: حسابي ← طرق الدخول.'
          : 'ادخل برقم هاتفك لتفتح حسابك.',
      type: SnackType.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    // نُغلق الشاشة عند اكتمال تحقق مطابق لنيّة المستخدم فقط — لا بمجرّد
    // تغيّر حالة الدخول، وإلا اختفت الشاشة قبل عرض سبب الرفض.
    // يغطّي هذا أيضاً التحقق التلقائي على أندرويد.
    ref.listen(phoneAuthControllerProvider, (previous, next) {
      if ((next.value?.verified ?? false) && mounted) {
        if (next.value?.mode == AuthMode.link) {
          showAppSnack(context, 'تم ربط الرقم بحسابك.', type: SnackType.success);
        }
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    });

    final state = ref.watch(phoneAuthControllerProvider);
    final phone = state.value?.phoneE164 ?? '';
    final errorMessage = state.hasError ? '${state.error}' : null;
    final linking = state.value?.mode == AuthMode.link;
    final error = state.error;
    final taken = linking &&
        error is AuthFailure &&
        error.isLinkedToAnotherAccount;
    // حساب جديد بلا ملف فقط ينتقل لحساب الرقم؛ الحساب القائم لا يُمسّ.
    final profile = ref.watch(currentProfileProvider);
    final canOpenOther = taken && profile.hasValue && profile.value == null;
    final canResend = _secondsLeft <= 0 && !state.isLoading;

    return AuthScaffold(
      onBack: () => Navigator.of(context).pop(),
      hero: const AuthBadge(icon: Icons.sms_outlined),
      title: 'تحقق من رقمك',
      subtitleWidget: Text.rich(
        TextSpan(
          style: const TextStyle(
            fontSize: 15,
            color: AppColors.textSecondary,
            height: 1.6,
          ),
          children: [
            const TextSpan(text: 'أرسلنا رمزاً من 6 أرقام إلى '),
            // عزل الرقم باتجاه LTR كي لا تنقلب «+» داخل الجملة العربية.
            TextSpan(
              text: '\u2066$phone\u2069',
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.edit_outlined, size: 17),
            label: const Text('تعديل رقم الهاتف'),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
          ),
        ),
        const SizedBox(height: 12),
        OtpInput(
          key: _otpKey,
          hasError: errorMessage != null,
          onChanged: (value) {
            setState(() => _code = value);
            ref.read(phoneAuthControllerProvider.notifier).clearError();
          },
          onCompleted: (_) => _verify(),
        ),
        if (errorMessage != null) ...[
          const SizedBox(height: 14),
          AuthErrorBanner(
            message: canOpenOther
                ? 'هذا الرقم له حساب في غيث. ادخل إليه بدل إنشاء حساب ثانٍ.'
                : taken
                    ? 'هذا الرقم مسجّل بحساب آخر. إذا كان الحسابان لك، تواصل مع الدعم.'
                    : errorMessage,
            actionLabel: canOpenOther ? 'الدخول إلى حسابي' : null,
            onAction: canOpenOther ? _openLinkedAccount : null,
          ),
        ],
        const SizedBox(height: 22),
        Center(
          child: _ResendSection(
            canResend: canResend,
            countdown: _formattedCountdown,
            onResend: _resend,
          ),
        ),
        const SizedBox(height: 26),
        LoadingButton(
          label: 'تحقق',
          loading: state.isLoading,
          onPressed: _code.length == 6 ? _verify : null,
        ),
      ],
    );
  }
}

class _ResendSection extends StatelessWidget {
  const _ResendSection({
    required this.canResend,
    required this.countdown,
    required this.onResend,
  });

  final bool canResend;
  final String countdown;
  final VoidCallback onResend;

  @override
  Widget build(BuildContext context) {
    if (canResend) {
      return TextButton.icon(
        onPressed: onResend,
        icon: const Icon(Icons.refresh_rounded, size: 18),
        label: const Text('إعادة إرسال الرمز'),
      );
    }

    // عدّاد في حبة سماوية بدل نص عائم.
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.water50,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text.rich(
        TextSpan(
          style: const TextStyle(
            fontSize: 13.5,
            color: AppColors.textSecondary,
          ),
          children: [
            const TextSpan(text: 'إعادة الإرسال خلال '),
            TextSpan(
              text: countdown,
              style: const TextStyle(
                color: AppColors.primaryDark,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}
