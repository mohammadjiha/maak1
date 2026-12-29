import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/auth/data/auth_repository.dart';
import 'package:maak/src/features/auth/presentation/login_screen.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/auth/application/phone_auth_controller.dart';
import 'package:maak/src/features/auth/data/phone_index_repository.dart';
import 'package:maak/src/features/auth/domain/auth_mode.dart';
import 'package:maak/src/features/auth/domain/auth_failure.dart';
import 'package:maak/src/features/auth/presentation/widgets/digit_input.dart';
import 'package:maak/src/features/auth/presentation/widgets/phone_field.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// شاشة الدخول تعرض نوع الحساب المختار (محفوظ في SharedPreferences)،
/// فنمرّر نسخة وهمية منها كما في التطبيق.
/// يحاكي أندرويد حين يتحقق من الرقم بنفسه: يسجّل الدخول ويستدعي
/// [onAutoVerified] — قبل codeSent ([instant]) أو بعده.
class _AutoVerifyAuthRepository extends DevAuthRepository {
  _AutoVerifyAuthRepository({required this.instant});

  final bool instant;
  Future<void>? pendingAutoVerify;

  @override
  Future<OtpSession> sendOtp(
    String phoneE164, {
    int? resendToken,
    AutoVerifiedCallback? onAutoVerified,
    bool Function()? isCurrent,
  }) async {
    final session = await super.sendOtp(phoneE164);
    Future<void> autoVerify() async {
      final isNew = await verifyOtp(
        verificationId: session.verificationId,
        code: DevAuthRepository.devOtpCode,
      );
      await onAutoVerified?.call(isNew);
    }

    if (instant) {
      await autoVerify();
      return const OtpSession(verificationId: '', autoVerified: true);
    }
    pendingAutoVerify = Future.microtask(autoVerify);
    return session;
  }
}

Widget _wrap(Widget child, SharedPreferences prefs) {
  return ProviderScope(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    child: MaterialApp(
      locale: const Locale('ar'),
      home: Directionality(textDirection: TextDirection.rtl, child: child),
    ),
  );
}

void main() {
  group('validatePhone', () {
    final jordan = supportedCountries.first;

    test('يرفض الرقم الفارغ', () {
      expect(validatePhone(jordan, ''), isNotNull);
    });

    test('يرفض الرقم القصير', () {
      expect(validatePhone(jordan, '791234'), isNotNull);
    });

    test('يقبل رقماً صحيحاً بصفر أو بدونه', () {
      expect(validatePhone(jordan, '791234567'), isNull);
      expect(validatePhone(jordan, '0791234567'), isNull);
    });
  });

  group('أرقام الجوال', () {
    final jordan = supportedCountries.first;

    test('يقبل الأرقام العربية-الهندية', () {
      expect(validatePhone(jordan, '٠٧٩١٢٣٤٥٦٧'), isNull);
      expect(toE164(jordan, '٠٧٩١٢٣٤٥٦٧'), '+962791234567');
      expect(normalizeDigits('۰۷۹'), '079');
    });

    test('يقبل الرقم مع مفتاح الدولة', () {
      expect(toE164(jordan, '+962 79 123 4567'), '+962791234567');
      expect(toE164(jordan, '00962791234567'), '+962791234567');
      expect(validatePhone(jordan, '962791234567'), isNull);
    });

    test('يرفض الأرقام الأرضية وغير الجوال', () {
      expect(validatePhone(jordan, '0612345678'), contains('077'));
      expect(validatePhone(jordan, '0761234567'), isNotNull);
    });
  });

  group('toE164', () {
    final jordan = supportedCountries.first;

    test('يحذف الصفر الأول ويضيف مفتاح الدولة', () {
      expect(toE164(jordan, '0791234567'), '+962791234567');
      expect(toE164(jordan, '79 123 45ذ67'), '+962791234567');
    });
  });

  group('DevAuthRepository', () {
    test('يرفض الرمز الخاطئ ويقبل الصحيح', () async {
      final repo = DevAuthRepository();
      final session = await repo.sendOtp('+962791234567');

      await expectLater(
        repo.verifyOtp(verificationId: session.verificationId, code: '000000'),
        throwsA(isA<Exception>()),
      );
      expect(repo.currentUserId, isNull);

      await repo.verifyOtp(
        verificationId: session.verificationId,
        code: DevAuthRepository.devOtpCode,
      );
      expect(repo.currentUserId, isNotNull);
    });
  });

  group('نيّة المستخدم في مسار الهاتف', () {
    Future<ProviderContainer> makeContainer() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      return ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
    }

    test('الرقم يُفهرس فور نجاح التحقق لا عند إكمال البيانات', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);
      final controller = container.read(phoneAuthControllerProvider.notifier);
      const phone = '+962795555555';
      final index = container.read(phoneIndexRepositoryProvider);

      expect(await index.isRegistered(phone), isFalse);

      await controller.sendOtp(phone, mode: AuthMode.signUp);
      await controller.verifyOtp('123456');

      // لم تُستكمل البيانات بعد، ومع ذلك الرقم محجوز.
      expect(await index.isRegistered(phone), isTrue);

      // محاولة إنشاء حساب ثانٍ بنفس الرقم تُرفض قبل إرسال أي رسالة.
      final sent = await controller.sendOtp(phone, mode: AuthMode.signUp);
      expect(sent, isFalse);
    });

    test('لا يُرسل رمزاً أصلاً إذا كان الرقم مسجّلاً عند إنشاء حساب', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);
      final controller = container.read(phoneAuthControllerProvider.notifier);
      const phone = '+962793333333';

      await container
          .read(phoneIndexRepositoryProvider)
          .register(phoneE164: phone, uid: 'someone');

      final sent = await controller.sendOtp(phone, mode: AuthMode.signUp);

      expect(sent, isFalse, reason: 'لا يجب استهلاك رسالة');
      expect(
        container.read(phoneAuthControllerProvider).error.toString(),
        contains('مسجّل مسبقاً'),
      );
      // لم تُفتح جلسة تحقق، فلا انتقال لشاشة الرمز.
      expect(
        container.read(phoneAuthControllerProvider).value?.codeSent ?? false,
        isFalse,
      );
    });

    test('الدخول برقم غير مسجّل يُرفض بعد الرمز ولا يبقى حساب', () async {
      // الفهرس لا يحكم قبل الإرسال (حسابات أقدم منه ليست فيه)؛ الحكم بعد
      // الرمز من Firebase: رقم جديد في وضع الدخول يُحذف حسابه فوراً.
      final container = await makeContainer();
      addTearDown(container.dispose);
      final controller = container.read(phoneAuthControllerProvider.notifier);

      final sent = await controller.sendOtp(
        '+962794444444',
        mode: AuthMode.signIn,
      );
      expect(sent, isTrue);

      final ok = await controller.verifyOtp(DevAuthRepository.devOtpCode);
      expect(ok, isFalse);
      expect(
        container.read(phoneAuthControllerProvider).error.toString(),
        contains('لا يوجد حساب'),
      );
      expect(container.read(authRepositoryProvider).currentUserId, isNull);
    });

    test('بصمة الرقم ثابتة ولا تكشف الرقم نفسه', () {
      const phone = '+962791234567';
      final fingerprint = phoneFingerprint(phone);

      expect(fingerprint, phoneFingerprint(phone));
      expect(fingerprint, isNot(contains('962')));
      expect(fingerprint.length, 64);
    });

    test('لا يُعاد فهرسة الرقم عند تسجيل دخول حساب قائم', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);
      final controller = container.read(phoneAuthControllerProvider.notifier);
      const phone = '+962796666666';

      // إنشاء الحساب يفهرس الرقم مرة واحدة.
      await controller.sendOtp(phone, mode: AuthMode.signUp);
      expect(await controller.verifyOtp('123456'), isTrue);

      // الدخول لاحقاً لا يحاول الكتابة ثانيةً — القواعد تمنع التعديل.
      await container.read(authRepositoryProvider).signOut();
      await controller.sendOtp(phone, mode: AuthMode.signIn);
      expect(await controller.verifyOtp('123456'), isTrue);
    });

    test('الفحص بعد الرمز يمسك الفهرس القديم ولا يترك حساباً يتيماً', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);
      final controller = container.read(phoneAuthControllerProvider.notifier);
      const phone = '+962792222222';

      // الفهرس يقول إن الرقم مسجّل، لكن المصادقة لا تعرفه — حالة تعارض.
      await container
          .read(phoneIndexRepositoryProvider)
          .register(phoneE164: phone, uid: 'stale');

      expect(
        await controller.sendOtp(phone, mode: AuthMode.signIn),
        isTrue,
        reason: 'الفحص المسبق يمرّ لأن الفهرس يقول مسجّل',
      );

      final ok = await controller.verifyOtp('123456');

      expect(ok, isFalse);
      expect(
        container.read(phoneAuthControllerProvider).error.toString(),
        contains('لا يوجد حساب'),
      );
      // الحساب الذي أنشأه Firebase تلقائياً يُحذف.
      expect(container.read(authRepositoryProvider).currentUserId, isNull);
    });
  });

  group('التحقق التلقائي على أندرويد', () {
    Future<(ProviderContainer, _AutoVerifyAuthRepository)> makeContainer({
      required bool instant,
    }) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = _AutoVerifyAuthRepository(instant: instant);
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authRepositoryProvider.overrideWithValue(repo),
        ],
      );
      return (container, repo);
    }

    test('بعد إرسال الرمز: يعلن الاكتمال ويفهرس الرقم الجديد', () async {
      final (container, repo) = await makeContainer(instant: false);
      addTearDown(container.dispose);
      const phone = '+962797777777';

      final sent = await container
          .read(phoneAuthControllerProvider.notifier)
          .sendOtp(phone, mode: AuthMode.auto);
      expect(sent, isTrue);
      await repo.pendingAutoVerify;

      final state = container.read(phoneAuthControllerProvider);
      expect(state.value?.verified, isTrue, reason: 'تُغلق شاشة الرمز');
      expect(
        await container.read(phoneIndexRepositoryProvider).isRegistered(phone),
        isTrue,
      );
    });

    test('تحقق فوري دون رسالة: لا تبقى الحالة «أُرسل الرمز»', () async {
      final (container, _) = await makeContainer(instant: true);
      addTearDown(container.dispose);

      final sent = await container
          .read(phoneAuthControllerProvider.notifier)
          .sendOtp('+962798888888', mode: AuthMode.auto);

      expect(sent, isTrue);
      expect(container.read(phoneAuthControllerProvider).value?.verified, isTrue);
    });

    test('يرفض رقماً غير مسجّل في وضع الدخول ويحذف الحساب', () async {
      final (container, repo) = await makeContainer(instant: true);
      addTearDown(container.dispose);
      const phone = '+962799999999';
      // الفهرس قديم يقول مسجّل، فيمرّ الفحص المسبق.
      await container
          .read(phoneIndexRepositoryProvider)
          .register(phoneE164: phone, uid: 'stale');

      final sent = await container
          .read(phoneAuthControllerProvider.notifier)
          .sendOtp(phone, mode: AuthMode.signIn);

      expect(sent, isFalse);
      expect(
        container.read(phoneAuthControllerProvider).error.toString(),
        contains('لا يوجد حساب'),
      );
      expect(repo.currentUserId, isNull);
    });
  });

  test('رمز «يتطلب دخولاً حديثاً» له رسالة عربية ويُعرف من الواجهة', () {
    final failure = AuthFailure.fromCode('requires-recent-login');
    expect(failure.requiresRecentLogin, isTrue);
    expect(failure.message, contains('سجّل الخروج'));
  });

  testWidgets('شاشة الدخول تُظهر خطأ عند رقم غير مكتمل', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(_wrap(const LoginScreen(), prefs));

    await tester.enterText(find.byType(TextField), '7912');
    await tester.tap(find.text('إرسال رمز التحقق'));
    await tester.pump();

    expect(find.textContaining('9 أرقام'), findsOneWidget);
  });
}
