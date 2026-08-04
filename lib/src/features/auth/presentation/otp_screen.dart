import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../application/phone_auth_controller.dart';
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إرسال رمز جديد.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // نُغلق الشاشة عند اكتمال تحقق مطابق لنيّة المستخدم فقط — لا بمجرّد
    // تغيّر حالة الدخول، وإلا اختفت الشاشة قبل عرض سبب الرفض.
    // يغطّي هذا أيضاً التحقق التلقائي على أندرويد.
    ref.listen(phoneAuthControllerProvider, (previous, next) {
      if ((next.value?.verified ?? false) && mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    });

    final state = ref.watch(phoneAuthControllerProvider);
    final phone = state.value?.phoneE164 ?? '';
    final errorMessage = state.hasError ? '${state.error}' : null;
    final canResend = _secondsLeft <= 0 && !state.isLoading;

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
                    'تحقق من رقمك',
                    style: TextStyle(
                      fontSize: context.scale(28),
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: context.scale(10)),
                  Text.rich(
                    TextSpan(
                      style: TextStyle(
                        fontSize: context.scale(14),
                        color: AppColors.textSecondary,
                        height: 1.7,
                      ),
                      children: [
                        const TextSpan(text: 'أرسلنا رمزاً مكوّناً من 6 أرقام إلى '),
                        TextSpan(
                          text: phone,
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        foregroundColor: AppColors.primary,
                      ),
                      child: const Text('تعديل رقم الهاتف'),
                    ),
                  ),
                  SizedBox(height: context.scale(24)),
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
                    SizedBox(height: context.scale(12)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 16,
                          color: Colors.red.shade600,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            errorMessage,
                            style: TextStyle(
                              color: Colors.red.shade600,
                              fontSize: context.scale(13),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  SizedBox(height: context.scale(24)),
                  _ResendSection(
                    canResend: canResend,
                    countdown: _formattedCountdown,
                    onResend: _resend,
                  ),
                  SizedBox(height: context.scale(32)),
                  ElevatedButton(
                    onPressed: _code.length == 6 && !state.isLoading
                        ? _verify
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.navy,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppColors.navy.withValues(
                        alpha: 0.35,
                      ),
                    ),
                    child: state.isLoading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: Colors.white,
                            ),
                          )
                        : const Text('تحقق'),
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
      return TextButton(
        onPressed: onResend,
        style: TextButton.styleFrom(foregroundColor: AppColors.primary),
        child: const Text('إعادة إرسال الرمز'),
      );
    }

    return Text.rich(
      TextSpan(
        style: TextStyle(
          fontSize: context.scale(14),
          color: AppColors.textSecondary,
        ),
        children: [
          const TextSpan(text: 'إعادة الإرسال خلال '),
          TextSpan(
            text: countdown,
            style: const TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}
