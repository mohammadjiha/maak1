import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/auth/data/auth_repository.dart';
import 'package:maak/src/features/auth/presentation/login_screen.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/auth/application/phone_auth_controller.dart';
import 'package:maak/src/features/auth/data/phone_index_repository.dart';
import 'package:maak/src/features/auth/domain/auth_mode.dart';
import 'package:maak/src/features/auth/presentation/widgets/phone_field.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// شاشة الدخول تعرض نوع الحساب المختار (محفوظ في SharedPreferences)،
/// فنمرّر نسخة وهمية منها كما في التطبيق.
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

    test('لا يُرسل رمزاً عند الدخول برقم غير مسجّل', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);
      final controller = container.read(phoneAuthControllerProvider.notifier);

      final sent = await controller.sendOtp(
        '+962794444444',
        mode: AuthMode.signIn,
      );

      expect(sent, isFalse);
      expect(
        container.read(phoneAuthControllerProvider).error.toString(),
        contains('لا يوجد حساب'),
      );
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
