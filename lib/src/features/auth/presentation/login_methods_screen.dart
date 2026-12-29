import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/ds.dart';
import '../application/auth_providers.dart';
import '../application/phone_auth_controller.dart';
import '../domain/auth_failure.dart';
import 'link_email_screen.dart';
import 'link_phone_screen.dart';

/// طرق الدخول إلى الحساب: رقم مؤكَّد وبريد، كلاهما لنفس الحساب.
class LoginMethodsScreen extends ConsumerStatefulWidget {
  const LoginMethodsScreen({super.key});

  @override
  ConsumerState<LoginMethodsScreen> createState() => _LoginMethodsScreenState();
}

class _LoginMethodsScreenState extends ConsumerState<LoginMethodsScreen> {
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  /// التأكيد يتم خارج التطبيق (رابط الإيميل)، فنقرأ الحالة من الخادم.
  Future<void> _refresh() async {
    try {
      await ref.read(authRepositoryProvider).reloadEmailVerified();
    } on AuthFailure {
      // بلا اتصال: تبقى آخر حالة معروفة.
    }
    if (mounted) setState(() {});
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => screen));
    if (mounted) setState(() {});
  }

  Future<void> _resend() async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      await ref.read(authRepositoryProvider).sendEmailVerification();
      if (mounted) {
        showAppSnack(context, 'أرسلنا رابط التأكيد إلى بريدك.',
            type: SnackType.success);
      }
    } on AuthFailure catch (e) {
      if (mounted) showAppSnack(context, e.message, type: SnackType.error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(phoneAuthControllerProvider);
    final auth = ref.watch(authRepositoryProvider);
    final phone = auth.currentUserPhone ?? '';
    final email = auth.hasPassword ? auth.currentUserEmail ?? '' : '';
    final pending = email.isNotEmpty && !auth.isEmailVerified;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('طرق الدخول')),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'اربط رقمك وبريدك، وادخل بأيّهما إلى نفس الحساب.',
              style: TextStyle(color: AppColors.textSecondary, height: 1.6),
            ),
            const SizedBox(height: 16),
            _MethodCard(
              icon: Icons.phone_outlined,
              title: 'رقم الهاتف',
              value: phone.isEmpty ? 'غير مربوط' : '\u2066$phone\u2069',
              done: phone.isNotEmpty,
              actionLabel: phone.isEmpty ? 'ربط' : null,
              onAction: () => _open(const LinkPhoneScreen()),
            ),
            const SizedBox(height: 12),
            _MethodCard(
              icon: Icons.alternate_email_rounded,
              title: 'البريد الإلكتروني',
              value: email.isEmpty
                  ? 'غير مربوط'
                  : pending
                      ? '$email\nغير مؤكَّد. تأكيده اختياري، ويحمي استعادة كلمة المرور.'
                      : email,
              done: email.isNotEmpty && !pending,
              actionLabel: email.isEmpty
                  ? 'إضافة'
                  : pending
                      ? 'تأكيد'
                      : null,
              onAction: email.isEmpty
                  ? () => _open(const LinkEmailScreen())
                  : _sending
                      ? null
                      : _resend,
            ),
          ],
        ),
      ),
    );
  }
}

class _MethodCard extends StatelessWidget {
  const _MethodCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.done,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String value;
  final bool done;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(icon, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700),
                ),
                Text(
                  value,
                  style: const TextStyle(
                      fontSize: 13, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          if (actionLabel != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!))
          else if (done)
            const Icon(Icons.verified_rounded, color: AppColors.primary),
        ],
      ),
    );
  }
}
