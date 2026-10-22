import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:async';

import 'core/notifications/push_service.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'features/account_type/presentation/account_type_screen.dart';
import 'features/account_type/domain/account_type.dart';
import 'features/admin/application/admin_providers.dart';
import 'features/admin/presentation/admin_home.dart';
import 'features/admin/presentation/admin_web_gate.dart';
import 'features/admin/presentation/sections/admin_support_screen.dart';
import 'features/alerts/application/alerts_providers.dart';
import 'features/auth/application/auth_providers.dart';
import 'features/home/presentation/customer_shell.dart';
import 'features/stations/presentation/owner_gate.dart';
import 'features/onboarding/application/onboarding_providers.dart';
import 'features/onboarding/presentation/onboarding_screen.dart';
import 'features/profile/application/profile_providers.dart';
import 'features/profile/presentation/profile_completion_screen.dart';
import 'features/splash/presentation/splash_screen.dart';
import 'features/support/presentation/support_screen.dart';

/// مفتاح الملاحة العام: لفتح شاشة من خارج شجرة الواجهات (ضغط إشعار).
final appNavigatorKey = GlobalKey<NavigatorState>();

class MaakApp extends StatelessWidget {
  const MaakApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: appNavigatorKey,
      title: 'غيث',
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
  final _tapSubs = <StreamSubscription<String>>[];

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => _splashDone = true);
    });
    // ضغط إشعار رسالة دعم يفتح المحادثة نفسها (عند المستخدم أو المشرف).
    if (!kIsWeb && ref.read(firebaseReadyProvider)) {
      _tapSubs
        ..add(ref.read(notificationsServiceProvider).taps.listen(_openPayload))
        ..add(ref.read(pushServiceProvider).openedPayloads.listen(_openPayload));
    }
  }

  @override
  void dispose() {
    for (final s in _tapSubs) {
      s.cancel();
    }
    super.dispose();
  }

  Future<void> _openPayload(String payload) async {
    if (!payload.startsWith('ticket:')) return;
    final id = payload.substring('ticket:'.length);
    if (id.isEmpty) return;
    // الإشعار قد يفتح التطبيق وهو مغلق: ننتظر معرفة الحساب ونوعه أولاً.
    final uid = await ref.read(authStateProvider.future);
    if (uid == null || !mounted) return;
    final isAdmin = await ref.read(isAdminProvider.future);
    appNavigatorKey.currentState?.push(MaterialPageRoute(
      builder: (_) => isAdmin
          ? AdminTicketDetailScreen(ticketId: id)
          : TicketDetailScreen(ticketId: id),
    ));
  }

  @override
  Widget build(BuildContext context) {
    // عند تسجيل الدخول نحفظ توكن FCM ليصل الإشعار عبر الأجهزة.
    ref.listen(authStateProvider, (previous, next) {
      final uid = next.value;
      if (uid != null && ref.read(firebaseReadyProvider)) {
        ref.read(pushServiceProvider).saveTokenForUser(uid);
      }
    });
    // المشرف: توكنه في adminTokens ليصله إشعار كل رسالة دعم جديدة.
    ref.listen(isAdminProvider, (previous, next) {
      final uid = ref.read(authStateProvider).value;
      if (next.value == true && uid != null && !kIsWeb) {
        ref.read(pushServiceProvider).saveTokenForAdmin(uid);
      }
    });

    // الويب = لوحة المشرف فقط (لا عميل ولا صاحب محطة ولا تعريف).
    if (kIsWeb) return const AdminWebGate();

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
            // المشرف العام (وثيقة admins/{uid}) يدخل لوحة الإدارة مباشرة —
            // نفس الصلاحيات المفروضة في قواعد Firestore، لا شيء من جهة التطبيق.
            return ref.watch(isAdminProvider).when(
                  loading: () => const SplashScreen(),
                  error: (_, _) => _profileFlow(),
                  data: (isAdmin) =>
                      isAdmin ? const AdminHome() : _profileFlow(),
                );
          },
        );
  }

  /// تدفّق الحساب العادي: إكمال الملف ← لوحة صاحب المحطة أو العميل.
  Widget _profileFlow() {
    return ref.watch(currentProfileProvider).when(
          loading: () => const SplashScreen(),
          error: (error, stack) => _ProfileLoadError(error: error),
          data: (profile) => profile == null
              ? const ProfileCompletionScreen()
              // حساب أوقفه المشرف (حظر/تعطيل) لا يدخل التطبيق.
              : profile.isSuspended
                  ? _SuspendedAccount(blocked: profile.blocked)
                  : profile.accountType == AccountType.stationOwner
                      ? const OwnerGate()
                      : const CustomerShell(),
        );
  }
}

/// حساب موقوف من الإدارة: رسالة واضحة + خروج.
class _SuspendedAccount extends ConsumerWidget {
  const _SuspendedAccount({required this.blocked});
  final bool blocked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 104,
                  height: 104,
                  decoration: const BoxDecoration(
                    color: AppColors.dangerSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.block_rounded,
                      size: 46, color: AppColors.danger),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                blocked ? 'تم حظر حسابك' : 'حسابك معطّل مؤقتاً',
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                'أوقفت إدارة غيث هذا الحساب. إذا تعتقد أن هذا خطأ، تواصل معنا '
                'عبر بريد الدعم.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary, height: 1.6),
              ),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: () => ref.read(authRepositoryProvider).signOut(),
                icon: const Icon(Icons.logout_rounded),
                label: const Text('تسجيل الخروج'),
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52)),
              ),
            ],
          ),
        ),
      ),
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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 104,
                  height: 104,
                  decoration: const BoxDecoration(
                    color: AppColors.water50,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.cloud_off_rounded,
                      size: 46, color: AppColors.primary),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'تعذّر تحميل بياناتك',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                'تحقّق من اتصالك بالإنترنت ثم أعد المحاولة.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary, height: 1.6),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () => ref.invalidate(currentProfileProvider),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('إعادة المحاولة'),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => ref.read(authRepositoryProvider).signOut(),
                child: const Text('تسجيل الخروج'),
              ),
              if (kDebugMode) ...[
                const SizedBox(height: 16),
                Text(
                  '$error',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 11, color: AppColors.textSecondary),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
