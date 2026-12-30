import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../../auth/application/auth_providers.dart';
import '../application/driver_providers.dart';
import '../application/driver_signup_intent.dart';

/// الانضمام مندوب توصيل لمحطة برمز دعوة من صاحبها.
///
/// [onboarding]: من اختار «مندوب توصيل» في أول شاشة يصلها بعد الدخول مباشرة
/// (بلا رجوع)، ومعه المتابعة كعميل أو الخروج.
class JoinAsDriverScreen extends ConsumerStatefulWidget {
  const JoinAsDriverScreen({super.key, this.onboarding = false});

  final bool onboarding;

  @override
  ConsumerState<JoinAsDriverScreen> createState() => _JoinAsDriverScreenState();
}

class _JoinAsDriverScreenState extends ConsumerState<JoinAsDriverScreen> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final ok =
        await ref.read(driverActionsProvider.notifier).join(_code.text);
    if (!mounted) return;
    if (ok) {
      await ref.read(driverSignupIntentProvider.notifier).set(false);
      if (!mounted) return;
      showAppSnack(context, 'انضممت مندوباً للمحطة', type: SnackType.success);
      Navigator.of(context).popUntil((r) => r.isFirst);
    } else {
      final error = ref.read(driverActionsProvider).error;
      showAppSnack(context, '${error ?? 'تعذّر الانضمام'}',
          type: SnackType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(driverActionsProvider).isLoading;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('الانضمام كمندوب توصيل'),
        automaticallyImplyLeading: !widget.onboarding,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'اطلب من صاحب المحطة رمز دعوة من «المندوبون» في تطبيقه، ثم اكتبه '
            'هنا. ستظهر لك الطلبات التي يسندها إليك فقط، ويُشارك موقعك مع '
            'العميل أثناء توصيل طلبه فقط.',
            style: TextStyle(height: 1.6),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _code,
            textCapitalization: TextCapitalization.characters,
            textAlign: TextAlign.center,
            maxLength: 12,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\- ]')),
            ],
            style: const TextStyle(fontSize: 22, letterSpacing: 4),
            decoration: const InputDecoration(
              hintText: 'رمز الدعوة',
              counterText: '',
            ),
            onSubmitted: (_) => busy ? null : _join(),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: busy ? null : _join,
              child: busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Text('انضمام'),
            ),
          ),
          if (widget.onboarding) ...[
            const SizedBox(height: 24),
            TextButton(
              onPressed: busy
                  ? null
                  : () => ref
                      .read(driverSignupIntentProvider.notifier)
                      .set(false),
              child: const Text('ما عندي رمز، أكمل كعميل'),
            ),
            TextButton(
              onPressed: busy
                  ? null
                  : () => ref.read(authRepositoryProvider).signOut(),
              child: const Text('تسجيل الخروج'),
            ),
          ],
        ],
      ),
    );
  }
}
