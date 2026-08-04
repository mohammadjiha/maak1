import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'features/account_type/presentation/account_type_screen.dart';
import 'features/account_type/domain/account_type.dart';
import 'features/auth/application/auth_providers.dart';
import 'features/home/presentation/customer_shell.dart';
import 'features/onboarding/application/onboarding_providers.dart';
import 'features/onboarding/presentation/onboarding_screen.dart';
import 'features/profile/application/profile_providers.dart';
import 'features/profile/presentation/profile_completion_screen.dart';
import 'features/splash/presentation/splash_screen.dart';

class MaakApp extends StatelessWidget {
  const MaakApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ماءك',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child!,
      ),
      home: const _AppEntry(),
    );
  }
}

/// يعرض السبلاش لمدة قصيرة، ثم: شاشات التعريف ← تسجيل الدخول ← الرئيسية.
class _AppEntry extends ConsumerStatefulWidget {
  const _AppEntry();

  @override
  ConsumerState<_AppEntry> createState() => _AppEntryState();
}

class _AppEntryState extends ConsumerState<_AppEntry> {
  bool _splashDone = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => _splashDone = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_splashDone) return const SplashScreen();

    if (!ref.watch(onboardingSeenProvider)) {
      return const OnboardingScreen();
    }

    // غير المسجّل يبدأ دائماً من اختيار نوع الحساب، ومنها إلى إنشاء حساب
    // أو تسجيل دخول. لا حاجة لفحص نوع الحساب هنا لأنه جزء من تلك الشاشة.
    return ref.watch(authStateProvider).when(
          loading: () => const SplashScreen(),
          error: (error, stack) => const AccountTypeScreen(),
          data: (userId) {
            if (userId == null) return const AccountTypeScreen();

            // بعد المصادقة: أكمل البيانات إن لم يوجد ملف في Firestore.
            // فشل القراءة ليس دليلاً على غياب الملف، فلا نطلب إدخال البيانات
            // من جديد بل نعرض خطأً قابلاً لإعادة المحاولة.
            return ref.watch(currentProfileProvider).when(
                  loading: () => const SplashScreen(),
                  error: (error, stack) => _ProfileLoadError(error: error),
                  data: (profile) => profile == null
                      ? const ProfileCompletionScreen()
                      : profile.accountType == AccountType.stationOwner
                          ? const _HomePlaceholder()
                          : const CustomerShell(),
                );
          },
        );
  }
}

/// يظهر عند تعذّر قراءة الملف الشخصي (انقطاع شبكة أو خطأ في Firestore).
class _ProfileLoadError extends ConsumerWidget {
  const _ProfileLoadError({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.cloud_off, size: 64, color: Colors.grey),
              const SizedBox(height: 20),
              const Text(
                'تعذّر تحميل بياناتك',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              const Text(
                'تحقّق من اتصالك بالإنترنت ثم أعد المحاولة.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => ref.invalidate(currentProfileProvider),
                child: const Text('إعادة المحاولة'),
              ),
              TextButton(
                onPressed: () => ref.read(authRepositoryProvider).signOut(),
                child: const Text('تسجيل الخروج'),
              ),
              if (kDebugMode) ...[
                const SizedBox(height: 16),
                Text(
                  '$error',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// شاشة مؤقتة إلى أن نبني الشاشة الرئيسية.
class _HomePlaceholder extends ConsumerWidget {
  const _HomePlaceholder();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('ماءك')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('لوحة صاحب المحطة — قيد الإنشاء'),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => ref.read(authRepositoryProvider).signOut(),
              child: const Text('تسجيل الخروج'),
            ),
          ],
        ),
      ),
    );
  }
}
