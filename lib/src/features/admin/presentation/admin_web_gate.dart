import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/application/email_auth_controller.dart';
import '../../splash/presentation/splash_screen.dart';
import '../application/admin_providers.dart';
import 'admin_home.dart';

/// بوابة الويب: هي لوحة المشرف فقط. تسجيل دخول ← فحص الصلاحية ← اللوحة.
/// لا يوجد أي تدفّق عميل/صاحب محطة على الويب.
class AdminWebGate extends ConsumerWidget {
  const AdminWebGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(authStateProvider).when(
          loading: () => const SplashScreen(),
          error: (_, _) => const _AdminLoginScreen(),
          data: (uid) {
            if (uid == null) return const _AdminLoginScreen();
            return ref.watch(isAdminProvider).when(
                  loading: () => const SplashScreen(),
                  error: (_, _) => const _NotAuthorized(),
                  data: (isAdmin) =>
                      isAdmin ? const AdminHome() : const _NotAuthorized(),
                );
          },
        );
  }
}

/// شاشة دخول المشرف (بريد + كلمة مرور) بتصميم ويب بسيط.
class _AdminLoginScreen extends ConsumerStatefulWidget {
  const _AdminLoginScreen();

  @override
  ConsumerState<_AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends ConsumerState<_AdminLoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  /// المشرف: الافتراضي أن تنتهي الجلسة بإغلاق المتصفح (جهاز مشترك محتمل)،
  /// إلا إن اختار «تذكرني» على جهازه.
  bool _remember = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(authRepositoryProvider)
          .setWebSessionPersistence(remember: _remember);
    } catch (_) {
      // المتصفح لا يدعم الخيار: يبقى السلوك الافتراضي.
    }
    final ok = await ref.read(emailAuthControllerProvider.notifier).signIn(
          email: _email.text.trim(),
          password: _password.text,
        );
    if (ok) TextInput.finishAutofillContext();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!ok) _error = 'تعذّر تسجيل الدخول. تحقّق من البريد وكلمة المرور.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.navy,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            width: 380,
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                      color: AppColors.primary, shape: BoxShape.circle),
                  child: const Icon(Icons.water_drop,
                      color: Colors.white, size: 28),
                ),
                const SizedBox(height: 16),
                const Center(
                  child: Text('لوحة تحكم المسؤول',
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: AppColors.navy)),
                ),
                const SizedBox(height: 4),
                const Center(
                  child: Text('غيث — إدارة المنصّة',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                ),
                const SizedBox(height: 24),
                AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                TextField(
                  controller: _email,
                  autofillHints: const [AutofillHints.email],
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'البريد الإلكتروني',
                    prefixIcon: Icon(Icons.email_outlined),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _password,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  onSubmitted: (_) => _login(),
                  decoration: const InputDecoration(
                    labelText: 'كلمة المرور',
                    prefixIcon: Icon(Icons.lock_outline),
                    border: OutlineInputBorder(),
                  ),
                ),
                    ],
                  ),
                ),
                CheckboxListTile(
                  value: _remember,
                  onChanged: (v) => setState(() => _remember = v ?? false),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  dense: true,
                  title: const Text('تذكرني على هذا الجهاز'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!,
                      style: const TextStyle(
                          color: AppColors.danger, fontSize: 13),
                      textAlign: TextAlign.center),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _busy ? null : _login,
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary),
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Text('تسجيل الدخول',
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Colors.white)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// يظهر لمستخدم مسجَّل لكنه ليس مشرفاً.
class _NotAuthorized extends ConsumerWidget {
  const _NotAuthorized();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: AppColors.navy,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.block, size: 64, color: Colors.white70),
            const SizedBox(height: 16),
            const Text('هذا الحساب ليس مشرفاً',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text('سجّل الدخول بحساب المسؤول.',
                style: TextStyle(color: Colors.white54)),
            const SizedBox(height: 20),
            OutlinedButton(
              onPressed: () => ref.read(authRepositoryProvider).signOut(),
              style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white54)),
              child: const Text('تسجيل الخروج'),
            ),
          ],
        ),
      ),
    );
  }
}
