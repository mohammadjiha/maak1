import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/app_errors.dart';
import '../../../../core/ui/app_snack.dart';
import '../../application/admin_providers.dart';
import '../../data/admin_repository.dart';
import '../widgets/admin_ui.dart';

/// حالة حساب الدخول للمستخدم من Firebase Authentication (عبر دالة الخادم).
final _loginStatusProvider =
    FutureProvider.autoDispose.family<AuthLoginStatus, String>((ref, uid) {
  return ref.read(adminRepositoryProvider)!.loginStatus(uid);
});

/// كلمة مرور المستخدم من لوحة المشرف: يبيّن إذا الحساب إله كلمة مرور أصلاً،
/// ويبعت رسالة إعادة التعيين على بريده، أو يولّد رابطاً يبعته المشرف بنفسه،
/// أو يعيّن كلمة مرور جديدة مباشرة.
class AdminPasswordControls extends ConsumerWidget {
  const AdminPasswordControls({
    super.key,
    required this.uid,
    this.fallbackEmail = '',
  });

  final String uid;

  /// البريد المحفوظ بملفه، للإرسال لو تعذّر الوصول لدالة الخادم.
  final String fallbackEmail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(adminRepositoryProvider)!;
    return ref.watch(_loginStatusProvider(uid)).when(
          loading: () => const _Note('بنتحقق من حساب الدخول…'),
          error: (e, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Note(friendlyError(e)),
              if (fallbackEmail.isNotEmpty)
                _sendEmailButton(context, repo, fallbackEmail),
            ],
          ),
          data: (s) {
            if (s.email.isEmpty) {
              return const _Note('حساب قديم مسجّل برقم الجوال بلا بريد. '
                  'الدخول بالرقم انلغى، فصاحبه بيحتاج حساباً جديداً بالبريد.');
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AdminInfoRow('بريد الدخول', s.email, ltr: true),
                _Note(s.hasPassword
                    ? 'الدخول بالبريد وكلمة المرور مفعّل.'
                    : 'ما إله كلمة مرور لسا، بتقدر تعيّنله وحدة جديدة.'),
                if (s.hasPassword) _sendEmailButton(context, repo, s.email),
                TextButton.icon(
                  onPressed: () => _copyLink(context, repo, s.email),
                  icon: const Icon(Icons.link_rounded, size: 18),
                  label: const Text('رابط إعادة التعيين لأبعته بنفسي'),
                ),
                TextButton.icon(
                  onPressed: () => _setPassword(context, ref, repo, s.email),
                  icon: const Icon(Icons.password_rounded, size: 18),
                  label: const Text('تعيين كلمة مرور جديدة'),
                ),
              ],
            );
          },
        );
  }

  Widget _sendEmailButton(
          BuildContext context, AdminRepository repo, String email) =>
      TextButton.icon(
        onPressed: () => runAdminAction(
          context,
          () => repo.sendPasswordReset(email),
          success: 'انبعت رابط إعادة التعيين على $email',
          confirmTitle: 'إرسال رابط إعادة التعيين على بريده؟',
          confirmMessage: email,
          confirmIcon: Icons.key_rounded,
        ),
        icon: const Icon(Icons.key_rounded, size: 18),
        label: const Text('إرسال رابط إعادة التعيين على بريده'),
      );

  Future<void> _copyLink(
      BuildContext context, AdminRepository repo, String email) async {
    String link;
    try {
      link = await repo.passwordResetLink(uid);
    } catch (e) {
      if (context.mounted) {
        showAppSnack(context, 'تعذّر التنفيذ: ${friendlyError(e)}',
            type: SnackType.error);
      }
      return;
    }
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('رابط إعادة التعيين'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ابعته لصاحب الحساب ($email)، بيفتحه وبيختار كلمة مرور '
                'جديدة. الرابط لاستخدام مرة وحدة وبتنتهي صلاحيته بعد ساعة.'),
            const SizedBox(height: 12),
            SelectableText(
              link,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إغلاق'),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: link));
              if (ctx.mounted) {
                Navigator.pop(ctx);
                showAppSnack(context, 'انتسخ الرابط', type: SnackType.success);
              }
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('نسخ الرابط'),
          ),
        ],
      ),
    );
  }

  Future<void> _setPassword(BuildContext context, WidgetRef ref,
      AdminRepository repo, String email) async {
    final controller = TextEditingController(text: _randomPassword());
    String? error;
    final password = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('تعيين كلمة مرور جديدة'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('لحساب $email. الكلمة القديمة بتبطل تشتغل فوراً.'),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: 'كلمة المرور الجديدة',
                  errorText: error,
                  suffixIcon: IconButton(
                    tooltip: 'توليد كلمة جديدة',
                    icon: const Icon(Icons.casino_outlined),
                    onPressed: () =>
                        setDialog(() => controller.text = _randomPassword()),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () {
                final value = controller.text.trim();
                if (value.length < 6) {
                  setDialog(() => error = '6 أحرف على الأقل');
                  return;
                }
                Navigator.pop(ctx, value);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    Future.delayed(const Duration(milliseconds: 500), controller.dispose);
    if (password == null || !context.mounted) return;
    final ok = await runAdminAction(
      context,
      () => repo.setPassword(uid, password),
      success: 'تغيّرت كلمة المرور',
    );
    ref.invalidate(_loginStatusProvider(uid));
    if (!ok || !context.mounted) return;
    // نعرض الكلمة مرة وحدة لينسخها المشرف ويبعتها لصاحب الحساب.
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('كلمة المرور الجديدة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ابعتها لصاحب الحساب، بيدخل فيها بالبريد $email.'),
            const SizedBox(height: 12),
            SelectableText(
              password,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: [
          ElevatedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: password));
              if (ctx.mounted) Navigator.pop(ctx);
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('نسخ وإغلاق'),
          ),
        ],
      ),
    );
  }
}

/// كلمة مرور عشوائية سهلة القراءة (بدون أحرف متشابهة مثل l و1 و0 وO).
String _randomPassword() {
  const chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789';
  final rnd = Random.secure();
  return List.generate(10, (_) => chars[rnd.nextInt(chars.length)]).join();
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(text,
            style: const TextStyle(
                fontSize: 12.5, height: 1.5, color: AppColors.textSecondary)),
      );
}
