import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:async';

import 'core/notifications/push_service.dart';
import 'core/persistence/local_store.dart';
import 'core/persistence/screen_journal.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'features/drivers/application/driver_providers.dart';
import 'features/drivers/application/driver_signup_intent.dart';
import 'features/drivers/presentation/driver_home_screen.dart';
import 'features/drivers/presentation/join_as_driver_screen.dart';
import 'features/account_type/application/account_type_providers.dart';
import 'features/account_type/presentation/account_type_screen.dart';
import 'features/account_type/presentation/role_mismatch_screen.dart';
import 'features/account_type/domain/account_type.dart';
import 'features/admin/application/admin_providers.dart';
import 'features/admin/presentation/admin_home.dart';
import 'features/admin/presentation/admin_web_gate.dart';
import 'features/alerts/application/alerts_providers.dart';
import 'features/alerts/presentation/notification_router.dart';
import 'features/auth/application/auth_providers.dart';
import 'features/auth/application/remember_me.dart';
import 'features/auth/presentation/confirm_email_screen.dart';
import 'features/home/presentation/customer_shell.dart';
import 'features/legal/legal_documents.dart';
import 'features/stations/presentation/owner_gate.dart';
import 'features/onboarding/application/onboarding_providers.dart';
import 'features/onboarding/presentation/onboarding_screen.dart';
import 'features/profile/application/account_deletion_controller.dart';
import 'features/profile/application/profile_providers.dart';
import 'features/profile/presentation/deleted_account_screen.dart';
import 'features/profile/presentation/profile_completion_screen.dart';
import 'features/splash/presentation/splash_screen.dart';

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

  /// دخل حساب مكتمل في هذه الجلسة.
  bool _hadProfile = false;

  void _closeProtectedScreens() =>
      appNavigatorKey.currentState?.popUntil((route) => route.isFirst);
  final _tapSubs = <StreamSubscription<String>>[];

  @override
  void initState() {
    super.initState();
    // حدّ أدنى قصير يكفي لظهور الشعار بنعومة (700ms)؛ ما بعده انتظار حقيقي
    // للحساب والملف (تُحمَّل بالتوازي من الآن عبر ref.listen في build) لا
    // مهلة ثابتة تؤخّر كل فتح للتطبيق.
    Future.delayed(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _splashDone = true);
    });
    // ضغط إشعار يفتح شاشته: الطلب، أو محادثته، أو محادثة المحطة، أو الدعم.
    if (!kIsWeb && ref.read(firebaseReadyProvider)) {
      final notifications = ref.read(notificationsServiceProvider);
      _tapSubs
        ..add(notifications.taps.listen(_openPayload))
        ..add(ref.read(pushServiceProvider).openedPayloads.listen(_openPayload));
      // إشعار محلي فُتح منه التطبيق بعد أن أُغلق.
      notifications.launchPayload().then((p) {
        if (p != null) _openPayload(p);
      });
    }
    // تنظيف ما انتهت صلاحيته من المسودات والشاشات المحفوظة (لكل الحسابات)،
    // بعد أول إطار كي لا يؤخّر الإقلاع.
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => ref.read(localStoreProvider).purgeExpired());
  }

  @override
  void dispose() {
    for (final s in _tapSubs) {
      s.cancel();
    }
    super.dispose();
  }

  Future<void> _openPayload(String payload) {
    // إشعار ضغطه المستخدم يتقدّم على استعادة آخر شاشة.
    StartupIntent.deepLinkOpened = true;
    return openNotificationPayload(
        ref, payload, () => appNavigatorKey.currentState);
  }

  /// يربط توكن هذا الجهاز بالحساب الحالي — إلا إن أوقف المستخدم الإشعارات.
  ///
  /// بعد وجود الملف فقط (المشرف لا ملف له): حساب جديد لم يكمل بياناته لا
  /// مكان لتوكنه بعد، ويُربط فور إنشاء ملفه.
  void _syncPushToken() {
    if (kIsWeb || !ref.read(firebaseReadyProvider)) return;
    final uid = ref.read(authStateProvider).value;
    if (uid == null || !ref.read(notificationsEnabledProvider)) return;
    if (ref.read(currentProfileProvider).value?.uid != uid &&
        ref.read(isAdminProvider).value != true) {
      return;
    }
    // الحساب الموقوف لا يدخل التطبيق، فلا معنى لوصول إشعاراته لهذا الجهاز.
    if (ref.read(currentProfileProvider).value?.isSuspended ?? false) return;
    final push = ref.read(pushServiceProvider);
    push.saveTokenForUser(uid);
    if (ref.read(isAdminProvider).value == true) push.saveTokenForAdmin(uid);
  }

  /// نوع الحساب الفعلي هو المحفوظ في ملفه، لا ما اختير قبل الدخول. من اختار
  /// «صاحب محطة» ودخل برقم حساب عميل (أو العكس) تظهر له شاشة توضيح قبل
  /// واجهته، بدل أن تتغيّر بصمت. الحساب نفسه لا يتغيّر (لا نوعه ولا محطته
  /// ولا طلباته)، ونحدّث الاختيار المحفوظ على الجهاز ليطابقه.
  void _alignAccountType(AccountType actual) {
    final chosen = ref.read(accountTypeProvider);
    // اختيار «مندوب» يخصّ حسابات العملاء؛ حساب محطة يُلغيه.
    if (actual != AccountType.customer) {
      ref.read(driverSignupIntentProvider.notifier).set(false);
    }
    if (chosen == actual) return;
    ref.read(accountTypeProvider.notifier).select(actual);
    if (chosen == null) return;
    ref.read(roleMismatchProvider.notifier).report(actual);
  }

  @override
  Widget build(BuildContext context) {
    // عند تسجيل الدخول نحفظ توكن FCM ليصل الإشعار عبر الأجهزة.
    ref.listen(authStateProvider, (previous, next) {
      if (next.value != null && next.value != previous?.value) {
        _syncPushToken();
      }
      // تنبيه اختلاف النوع يخصّ دخولاً واحداً: لا ينتقل لمستخدم بعده.
      if (next.value != previous?.value) {
        ref.read(roleMismatchProvider.notifier).clear();
      }
      // انتهت جلسة حساب مكتمل (خروج، أو إلغاء من الخادم): نغلق كل شاشة
      // مفتوحة فوق الجذر، فلا تبقى بياناته ظاهرة لمن بعده. محاولة دخول
      // مرفوضة لا ملف لها، فتبقى شاشتها لتعرض السبب.
      if (next.hasValue && next.value == null && _hadProfile) {
        _hadProfile = false;
        _closeProtectedScreens();
      }
    });
    // الحساب الجديد: حفظ التوكن قبل إنشاء ملفه ترفضه قواعد Firestore، فنعيده
    // فور اكتمال الملف وإلا لا تصله أي إشعارات حتى يعيد فتح التطبيق.
    ref.listen(currentProfileProvider, (previous, next) {
      final before = previous?.value;
      final profile = next.value;
      if (profile == null) return;
      _hadProfile = true;
      if (profile.isSuspended && !(before?.isSuspended ?? false)) {
        _closeProtectedScreens();
      }
      if (before == null) {
        _syncPushToken();
        _alignAccountType(profile.accountType);
      }
      // إيقاف الحساب أثناء استخدامه يفصل الجهاز، ورفع الإيقاف يعيد ربطه.
      if (!kIsWeb && ref.read(firebaseReadyProvider)) {
        final wasSuspended = before?.isSuspended ?? false;
        if (!wasSuspended && profile.isSuspended) {
          ref.read(pushServiceProvider).forgetDevice();
        } else if (wasSuspended && !profile.isSuspended) {
          _syncPushToken();
        }
      }
    });
    // المشرف: توكنه في adminTokens ليصله إشعار كل رسالة دعم جديدة.
    ref.listen(isAdminProvider, (previous, next) {
      if (next.value == true) _syncPushToken();
    });
    // مفتاح الإشعارات في الملف الشخصي يوقف إشعارات الخادم أيضاً، لا المحلية
    // وحدها: الإيقاف يفصل الجهاز عن الحساب، والتشغيل يعيد ربطه.
    ref.listen(notificationsEnabledProvider, (previous, enabled) {
      if (kIsWeb || !ref.read(firebaseReadyProvider)) return;
      if (enabled) {
        _syncPushToken();
      } else {
        ref.read(pushServiceProvider).forgetDevice();
      }
    });

    // الويب = لوحة المشرف فقط (لا عميل ولا صاحب محطة ولا تعريف).
    if (kIsWeb) return const AdminWebGate();

    if (!_splashDone) return const SplashScreen();

    // تعذّرت تهيئة Firebase في نسخة الإصدار: لا نفتح «وضع التطوير» (رمزه
    // الثابت 123456 وبياناته الوهمية) لمستخدم حقيقي.
    if (kReleaseMode && !ref.watch(firebaseReadyProvider)) {
      return const _BackendUnavailable();
    }

    if (!ref.watch(onboardingSeenProvider)) {
      return const OnboardingScreen();
    }

    // غير المسجّل يبدأ دائماً من اختيار نوع الحساب، ومنها إلى إنشاء حساب
    // أو تسجيل دخول. لا حاجة لفحص نوع الحساب هنا لأنه جزء من تلك الشاشة.
    // «تذكرني» معطّل في الجلسة السابقة: تُنهى قبل أن يظهر شيء من الحساب.
    if (!ref.watch(coldStartSessionPolicyProvider).hasValue &&
        !ref.watch(coldStartSessionPolicyProvider).hasError) {
      return const SplashScreen();
    }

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
    // بعد إكمال البيانات: العميل يؤكد بريده قبل واجهته، وصاحب المحطة قبل
    // توثيق محطته (OwnerGate).
    return ref.watch(currentProfileProvider).when(
          loading: () => const SplashScreen(),
          error: (error, stack) => _ProfileLoadError(error: error),
          data: (profile) => profile == null
              // لا ملف: حساب جديد يكمل بياناته، أو حساب محذوف نهائياً.
              ? ref.watch(accountDeletedProvider).when(
                    loading: () => const SplashScreen(),
                    error: (_, _) => const ProfileCompletionScreen(),
                    data: (deleted) => deleted
                        ? const DeletedAccountScreen()
                        : const ProfileCompletionScreen(),
                  )
              // حساب أوقفه المشرف (حظر/تعطيل) لا يدخل التطبيق.
              : profile.isSuspended
                  ? _SuspendedAccount(
                      blocked: profile.blocked,
                      reason: profile.suspendReason,
                    )
                  // اختار نوعاً ودخل لحساب بالنوع الآخر: نوضّح قبل المتابعة.
                  : ref.watch(roleMismatchProvider) == profile.accountType
                  ? RoleMismatchScreen(actual: profile.accountType)
                  : profile.accountType == AccountType.stationOwner
                      ? const OwnerGate()
                      : !ref.watch(emailConfirmedProvider)
                          ? const ConfirmEmailScreen()
                          // مندوب محطة (انضم بدعوة): واجهة التوصيل، ويبدّل
                          // متى شاء لواجهة العميل بنفس حسابه وبياناته.
                          : ref.watch(myDriverStationIdProvider) != null &&
                                  !ref.watch(driverCustomerModeProvider)
                              ? const DriverHomeScreen()
                              // اختار «مندوب توصيل» ولم ينضم بعد: رمز المحطة
                              // أولاً (أو المتابعة كعميل).
                              : ref.watch(myDriverStationIdProvider) == null &&
                                      ref.watch(driverSignupIntentProvider)
                                  ? const JoinAsDriverScreen(onboarding: true)
                                  : const CustomerShell(),
        );
  }
}

/// حساب سكّرته الإدارة: رسالة واضحة (مع سبب المشرف إن كتبه) + خروج.
class _SuspendedAccount extends ConsumerWidget {
  const _SuspendedAccount({required this.blocked, required this.reason});
  final bool blocked;
  final String reason;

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
                blocked ? 'تم إغلاق حسابك' : 'حسابك موقوف مؤقتاً',
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                blocked
                    ? 'سكّرت إدارة غيث هذا الحساب، وما بتقدر تستخدم التطبيق فيه.'
                    : 'أوقفت إدارة غيث هذا الحساب مؤقتاً لحين مراجعته.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: AppColors.textSecondary, height: 1.6),
              ),
              if (reason.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.dangerSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'رسالة الإدارة',
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.dangerInk),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        reason,
                        style: const TextStyle(
                            height: 1.6, color: AppColors.dangerInk),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              const Text(
                'إذا بتعتقد إنه في خطأ، تواصل معنا على $kLegalContactEmail',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: AppColors.textSecondary, fontSize: 13, height: 1.6),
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

/// نسخة الإصدار بلا اتصال بالخادم (تعذّرت تهيئة Firebase).
class _BackendUnavailable extends StatelessWidget {
  const _BackendUnavailable();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.cloud_off_rounded, size: 56, color: AppColors.primary),
              SizedBox(height: 20),
              Text(
                'تعذّر تشغيل غيث',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              SizedBox(height: 8),
              Text(
                'تحقّق من اتصالك بالإنترنت، ثم أغلق التطبيق وافتحه من جديد.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary, height: 1.6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
