import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/account_type/application/account_type_providers.dart';
import 'package:maak/src/features/account_type/domain/account_type.dart';
import 'package:maak/src/features/account_type/presentation/account_type_screen.dart';
import 'package:maak/src/features/auth/presentation/email_login_screen.dart';
import 'package:maak/src/features/auth/presentation/forgot_password_screen.dart';
import 'package:maak/src/features/auth/application/email_auth_controller.dart';
import 'package:maak/src/features/auth/domain/auth_failure.dart';
import 'package:maak/src/features/auth/domain/auth_mode.dart';
import 'package:maak/src/features/drivers/application/driver_signup_intent.dart';
import 'package:maak/src/features/drivers/presentation/join_as_driver_screen.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Widget> _wrap(Widget child) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();

  return ProviderScope(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    child: MaterialApp(
      locale: const Locale('ar'),
      home: Directionality(textDirection: TextDirection.rtl, child: child),
    ),
  );
}

void main() {
  for (final (card, title, signUpTitle) in [
    ('عميل', 'دخول العميل', 'حساب عميل جديد'),
    ('صاحب محطة', 'دخول صاحب المحطة', 'حساب محطة جديد'),
  ]) {
    testWidgets('$card: ضغطة تفتح صفحة البريد، والنوع ظاهر في كل صفحة',
        (tester) async {
      tester.view.physicalSize = const Size(400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(await _wrap(const AccountTypeScreen()));
      // الشاشة الأولى تسأل عن النوع فقط.
      expect(find.byType(ElevatedButton), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);

      await tester.tap(find.text(card));
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      expect(find.text('حساب $card'), findsOneWidget);
      expect(find.text('البريد الإلكتروني'), findsOneWidget);
      // لا دخول ولا تسجيل بالرقم.
      expect(find.textContaining('رقم'), findsNothing);
      expect(find.textContaining('شروط الاستخدام', findRichText: true),
          findsOneWidget);

      await tester.tap(find.text('إنشاء حساب'));
      await tester.pumpAndSettle();
      expect(find.text(signUpTitle), findsOneWidget);
      expect(find.text('تأكيد كلمة المرور'), findsOneWidget);
    });
  }

  testWidgets('مندوب توصيل: حساب عميل بنيّة الانضمام، والعميل يلغيها',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        locale: Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: AccountTypeScreen(),
        ),
      ),
    ));

    await tester.ensureVisible(find.text('مندوب توصيل'));
    await tester.pump();
    await tester.tap(find.text('مندوب توصيل'));
    await tester.pumpAndSettle();
    expect(container.read(accountTypeProvider), AccountType.customer);
    expect(container.read(driverSignupIntentProvider), isTrue);
    expect(prefs.getBool('driver_signup_intent'), isTrue);
    expect(find.text('دخول المندوب'), findsOneWidget);
    expect(find.text('مندوب توصيل'), findsOneWidget); // شارة النوع

    await tester.tap(find.text('إنشاء حساب').last);
    await tester.pumpAndSettle();
    expect(find.text('حساب مندوب جديد'), findsOneWidget);

    // الرجوع واختيار «عميل» يلغي نيّة المندوب.
    Navigator.of(tester.element(find.text('حساب مندوب جديد')))
        .popUntil((r) => r.isFirst);
    await tester.pumpAndSettle();
    await tester.tap(find.text('عميل'));
    await tester.pumpAndSettle();
    expect(container.read(driverSignupIntentProvider), isFalse);
    expect(find.text('دخول العميل'), findsOneWidget);
  });

  testWidgets('شاشة الرمز بعد الدخول: بلا رجوع، و«أكمل كعميل» يلغي النيّة',
      (tester) async {
    SharedPreferences.setMockInitialValues({'driver_signup_intent': true});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: JoinAsDriverScreen(onboarding: true)),
    ));
    expect(find.byType(BackButton), findsNothing);
    expect(find.text('تسجيل الخروج'), findsOneWidget);
    await tester.tap(find.text('ما عندي رمز، أكمل كعميل'));
    await tester.pumpAndSettle();
    expect(container.read(driverSignupIntentProvider), isFalse);
    expect(prefs.getBool('driver_signup_intent'), isNull);
  });

  testWidgets('اختيار نوع الحساب يُحفظ قبل فتح شاشة المصادقة', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('ar'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: AccountTypeScreen(),
          ),
        ),
      ),
    );

    expect(container.read(accountTypeProvider), isNull);

    // البطاقة الثانية خارج حدود شاشة الاختبار الافتراضية.
    await tester.ensureVisible(find.text('صاحب محطة'));
    await tester.pump();
    await tester.tap(find.text('صاحب محطة'));
    await tester.pumpAndSettle();

    expect(container.read(accountTypeProvider), AccountType.stationOwner);
  });

  testWidgets('رابط التبديل ينقل من الدخول إلى إنشاء الحساب', (tester) async {
    await tester.pumpWidget(
      await _wrap(const EmailLoginScreen()),
    );

    expect(find.text('ليس لديك حساب؟'), findsOneWidget);
    await tester.ensureVisible(find.widgetWithText(TextButton, 'إنشاء حساب'));
    await tester.pump();
    await tester.tap(find.widgetWithText(TextButton, 'إنشاء حساب'));
    await tester.pumpAndSettle();

    expect(find.text('تأكيد كلمة المرور'), findsOneWidget);
  });

  testWidgets('شاشة البريد بوضع التسجيل تطلب تأكيد كلمة المرور', (tester) async {
    await tester.pumpWidget(
      await _wrap(const EmailLoginScreen(mode: AuthMode.signUp)),
    );

    expect(find.text('تأكيد كلمة المرور'), findsOneWidget);
    // "نسيت كلمة المرور؟" لا معنى لها أثناء إنشاء حساب جديد.
    expect(find.text('نسيت كلمة المرور؟'), findsNothing);
  });

  testWidgets('شاشة البريد بوضع الدخول تُظهر استعادة كلمة المرور', (tester) async {
    await tester.pumpWidget(await _wrap(const EmailLoginScreen()));

    expect(find.text('نسيت كلمة المرور؟'), findsOneWidget);
    expect(find.text('تأكيد كلمة المرور'), findsNothing);
  });

  testWidgets('شاشة البريد تحتفظ بالبريد الممرَّر إليها', (tester) async {
    await tester.pumpWidget(
      await _wrap(const EmailLoginScreen(initialEmail: 'a@b.com')),
    );

    expect(find.text('a@b.com'), findsOneWidget);
  });

  testWidgets('رابط الاستعادة يفتح نموذج البريد مباشرة ويحمل البريد المكتوب',
      (tester) async {
    await tester
        .pumpWidget(await _wrap(const EmailLoginScreen(initialEmail: 'a@b.co')));
    await tester.ensureVisible(find.text('نسيت كلمة المرور؟'));
    await tester.pump();
    await tester.tap(find.text('نسيت كلمة المرور؟'));
    await tester.pumpAndSettle();

    expect(find.byType(ForgotPasswordScreen), findsOneWidget);
    expect(find.text('a@b.co'), findsOneWidget);
    await tester.tap(find.text('إرسال رابط الاستعادة'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('تحقّق من بريدك'), findsOneWidget);
  });

  test('خطأ البريد المستخدم مسبقاً يحمل رمزه ليُعرض إجراء الدخول', () {
    final failure = AuthFailure.fromCode('email-already-in-use');

    expect(failure.isEmailAlreadyInUse, isTrue);
    expect(failure.message, 'هذا البريد مسجّل مسبقاً.');
    expect(AuthFailure.fromCode('weak-password').isEmailAlreadyInUse, isFalse);
  });

  testWidgets('خطأ محاولة سابقة لا يظهر عند إعادة فتح شاشة الدخول',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    // محاولة فاشلة سابقة تترك خطأً في الحالة المشتركة.
    await tester.runAsync(() => container
        .read(emailAuthControllerProvider.notifier)
        .signIn(email: 'a@x.com', password: '1'));
    expect(container.read(emailAuthControllerProvider).hasError, isTrue);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('ar'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: EmailLoginScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(container.read(emailAuthControllerProvider).hasError, isFalse);
  });
}
