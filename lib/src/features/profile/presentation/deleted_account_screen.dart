import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../auth/application/auth_providers.dart';
import '../application/account_deletion_controller.dart';

/// دخول لحساب محذوف نهائياً (حذفه صاحبه وانقطع الحذف، أو حذفه المشرف):
/// يكمل الحذف ويحذف حساب الدخول نفسه، فلا يعود صاحبه يدخل به.
class DeletedAccountScreen extends ConsumerStatefulWidget {
  const DeletedAccountScreen({super.key});

  @override
  ConsumerState<DeletedAccountScreen> createState() =>
      _DeletedAccountScreenState();
}

class _DeletedAccountScreenState extends ConsumerState<DeletedAccountScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // الحذف شغّال من شاشة الملف (انمسح الملف قبل حساب الدخول): هو يكمله.
      if (ref.read(accountDeletionProvider).isLoading) return;
      final ok =
          await ref.read(accountDeletionProvider.notifier).finishDeletion();
      if (!ok && mounted) await ref.read(authRepositoryProvider).signOut();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.person_off_rounded,
                  size: 64, color: AppColors.textSecondary),
              const SizedBox(height: 20),
              const Text(
                'هذا الحساب محذوف',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                'انحذف هذا الحساب نهائياً وما بتقدر تدخل فيه. لو بدك تستخدم '
                'غيث من جديد، أنشئ حساباً جديداً ببريد آخر.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary, height: 1.6),
              ),
              const SizedBox(height: 24),
              OutlinedButton(
                onPressed: () => ref.read(authRepositoryProvider).signOut(),
                child: const Text('رجوع'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
