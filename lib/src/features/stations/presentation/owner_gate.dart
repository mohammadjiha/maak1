import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../alerts/application/alerts_providers.dart';
import '../../auth/application/auth_providers.dart';
import '../../home/presentation/owner_shell.dart';
import '../../splash/presentation/splash_screen.dart';
import '../application/station_owner_providers.dart';
import '../domain/station.dart';
import 'station_info_form_screen.dart';

/// بوابة صاحب المحطة: لا يدخل لوحته إلا بعد اعتماد الإدارة لمحطته.
/// أنشأ محطته ← أرسل الطلب ← «قيد المراجعة» ← عند الموافقة يصله إشعار ويدخل.
class OwnerGate extends ConsumerWidget {
  const OwnerGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // عند تحوّل حالة التوثيق من (غير موثّق) إلى (موثّق) نُطلق إشعار الموافقة.
    ref.listen<AsyncValue<Station?>>(myStationProvider, (prev, next) {
      final was = prev?.value?.isVerified ?? false;
      final now = next.value?.isVerified ?? false;
      if (!was && now) {
        ref.read(notificationsServiceProvider).show(
              id: 9001,
              title: 'تمت الموافقة على محطتك ✅',
              body: 'يمكنك الآن إدارة محطتك واستقبال الطلبات.',
            );
      }
    });

    return ref.watch(myStationProvider).when(
          loading: () => const SplashScreen(),
          error: (_, __) => const OwnerShell(),
          data: (station) {
            if (station == null) return const _SubmitScreen();
            if (!station.isVerified) return _PendingScreen(station: station);
            return const OwnerShell();
          },
        );
  }
}

/// المالك لم ينشئ محطته بعد — يرسل طلب التوثيق بإنشائها.
class _SubmitScreen extends ConsumerWidget {
  const _SubmitScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(createStationProvider).isLoading;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.store_mall_directory_outlined,
                  size: 72, color: AppColors.primary),
              const SizedBox(height: 20),
              const Text('سجّل محطتك',
                  style:
                      TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              const Text(
                'لتبدأ باستقبال الطلبات، أنشئ محطتك وأرسل طلب التوثيق. '
                'سيراجعه فريق الإدارة، وعند الموافقة يصلك إشعار وتُفتح لك اللوحة.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary, height: 1.6),
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          final ok = await ref
                              .read(createStationProvider.notifier)
                              .create();
                          if (context.mounted && !ok) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('تعذّر إرسال الطلب، حاول ثانية.')),
                            );
                          }
                        },
                  icon: busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.send),
                  label: const Text('إنشاء محطتي وإرسال الطلب'),
                ),
              ),
              TextButton(
                onPressed: () => ref.read(authRepositoryProvider).signOut(),
                child: const Text('تسجيل الخروج'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// طلب المحطة قيد المراجعة — بانتظار موافقة الإدارة.
class _PendingScreen extends ConsumerWidget {
  const _PendingScreen({required this.station});

  final Station station;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final complete = station.isInfoComplete;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const SizedBox(height: 20),
              Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.15),
                    shape: BoxShape.circle),
                child: const Icon(Icons.hourglass_top,
                    size: 46, color: Colors.orange),
              ),
              const SizedBox(height: 20),
              const Text('طلبك قيد المراجعة',
                  style:
                      TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Text('محطة ${station.name}',
                  style: const TextStyle(
                      color: AppColors.textSecondary, fontSize: 15)),
              const SizedBox(height: 6),
              const Text(
                'يراجع فريق الإدارة بياناتك الآن. عند الموافقة يصلك إشعار '
                'وتُفتح لك لوحة إدارة المحطة تلقائياً.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary, height: 1.6),
              ),
              const SizedBox(height: 24),
              _StepsCard(complete: complete),
              const SizedBox(height: 20),
              if (!complete)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline,
                          color: Colors.orange, size: 20),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'أكمل بيانات محطتك (الموقع، الجوال، ساعات العمل) '
                          'لتسريع اعتمادها.',
                          style: TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => StationInfoFormScreen(station: station),
                    ),
                  ),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(complete
                      ? 'تعديل بيانات المحطة'
                      : 'استكمال بيانات المحطة'),
                ),
              ),
              TextButton(
                onPressed: () => ref.read(authRepositoryProvider).signOut(),
                child: const Text('تسجيل الخروج'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepsCard extends StatelessWidget {
  const _StepsCard({required this.complete});
  final bool complete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          _step(true, 'تقديم الطلب', 'تم إنشاء محطتك بنجاح'),
          _step(complete, 'استكمال البيانات',
              complete ? 'البيانات مكتملة' : 'بانتظار إكمال بياناتك'),
          _step(false, 'المراجعة اليدوية', 'قيد التنفيذ حالياً', last: true),
        ],
      ),
    );
  }

  Widget _step(bool done, String title, String sub, {bool last = false}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Icon(done ? Icons.check_circle : Icons.radio_button_unchecked,
                color: done ? Colors.green : AppColors.textSecondary,
                size: 22),
            if (!last)
              Container(width: 2, height: 26, color: AppColors.border),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(sub,
                    style: const TextStyle(
                        color: AppColors.textSecondary, fontSize: 12)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
