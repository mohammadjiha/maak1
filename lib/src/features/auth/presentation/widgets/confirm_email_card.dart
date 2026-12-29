import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/ui/app_errors.dart';
import '../../../../core/ui/app_snack.dart';
import '../../application/auth_providers.dart';
import '../../domain/auth_failure.dart';

/// «بريدك غير مؤكّد»: يفحص التأكيد عند الفتح وعند الرجوع للتطبيق، ويستدعي
/// [onConfirmed] حين يتأكد، مع إعادة إرسال الرابط.
class ConfirmEmailCard extends ConsumerStatefulWidget {
  const ConfirmEmailCard({
    super.key,
    required this.note,
    required this.onConfirmed,
  });

  /// ما الذي يتوقف على التأكيد.
  final String note;
  final Future<void> Function() onConfirmed;

  @override
  ConsumerState<ConfirmEmailCard> createState() => _ConfirmEmailCardState();
}

class _ConfirmEmailCardState extends ConsumerState<ConfirmEmailCard>
    with WidgetsBindingObserver {
  static const _cooldown = 60;

  bool _busy = false;
  int _wait = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check(silent: true));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // رجع من تطبيق البريد بعد فتح الرابط.
    if (state == AppLifecycleState.resumed) _check(silent: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, {bool silent = false}) async {
    if (_busy || !mounted) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted && !silent) {
        showAppSnack(
          context,
          error is AuthFailure ? error.message : friendlyError(error),
          type: SnackType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _check({bool silent = false}) => _run(() async {
        final confirmed =
            await ref.read(authRepositoryProvider).reloadEmailVerified();
        if (!mounted) return;
        if (confirmed) {
          await widget.onConfirmed();
          if (mounted && !silent) {
            showAppSnack(context, 'تأكّد بريدك.', type: SnackType.success);
          }
        } else if (!silent) {
          showAppSnack(
            context,
            'لم يتأكد بريدك بعد. افتح الرابط واضغط «تأكيد بريدي».',
            type: SnackType.error,
          );
        }
      }, silent: silent);

  Future<void> _resend() => _run(() async {
        await ref.read(authRepositoryProvider).sendEmailVerification();
        if (!mounted) return;
        showAppSnack(context, 'أرسلنا رابط التأكيد إلى بريدك.',
            type: SnackType.success);
        setState(() => _wait = _cooldown);
        _timer?.cancel();
        _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (_wait <= 1) timer.cancel();
          setState(() => _wait--);
        });
      });

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(authRepositoryProvider).currentUserEmail ?? '';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: AppRadius.control,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.mark_email_unread_outlined,
                  color: AppColors.warning, size: 22),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'بريدك غير مؤكّد',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.warningInk,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'افتح رابط التأكيد الذي أرسلناه إلى '),
                TextSpan(
                  // عزل الاتجاه: البريد لاتيني داخل جملة عربية.
                  text: '\u2066$email\u2069',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                TextSpan(
                    text: '. ${widget.note} إذا لم تجده، تفقّد مجلد الرسائل '
                        'غير المرغوبة (Spam).'),
              ],
            ),
            style: const TextStyle(
                fontSize: 13, height: 1.6, color: AppColors.warningInk),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: _busy ? null : _check,
            child: const Text('أكّدت بريدي'),
          ),
          TextButton(
            onPressed: _busy || _wait > 0 ? null : _resend,
            child: Text(_wait > 0
                ? 'إعادة الإرسال بعد $_wait ثانية'
                : 'إعادة إرسال الرابط'),
          ),
        ],
      ),
    );
  }
}
