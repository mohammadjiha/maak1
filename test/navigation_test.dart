import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/account_type/application/account_type_providers.dart';
import 'package:maak/src/features/account_type/domain/account_type.dart';
import 'package:maak/src/features/account_type/presentation/account_type_screen.dart';
import 'package:maak/src/features/auth/presentation/email_login_screen.dart';
import 'package:maak/src/features/auth/presentation/forgot_password_screen.dart';
import 'package:maak/src/features/auth/application/phone_auth_controller.dart';
import 'package:maak/src/features/auth/domain/auth_failure.dart';
import 'package:maak/src/features/auth/domain/auth_mode.dart';
import 'package:maak/src/features/auth/presentation/login_screen.dart';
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
  for (final (card, title, emailTitle, signUpTitle) in [
    ('عميل', 'دخول العميل', 'دخول العميل بالبريد', 'حساب عميل جديد بالبريد'),
    (
      'صاحب محطة',
      'دخول صاحب المحطة',
      'دخول صاحب المحطة بالبريد',
      'حساب محطة جديد بالبريد'
    ),
  ]) {
    testWidgets('$card: ضغطة تفتح صفحة الرقم، والنوع ظاهر في كل صفحة',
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
      expect(find.text('إرسال رمز التحقق'), findsOneWidget);
      // الرقم المسجّل يدخل حسابه ولا يُرفض ولا يتكرر.
      expect(tester.widget<LoginScreen>(find.byType(LoginScreen)).mode,
          AuthMode.auto);

      await tester.tap(find.text('الدخول بالبريد الإلكتروني'));
      await tester.pumpAndSettle();
      expect(find.text(emailTitle), findsOneWidget);
      expect(find.text('حساب $card'), findsOneWidget);

      await tester.tap(find.text('إنشاء حساب'));
      await tester.pumpAndSettle();
      expect(find.text(signUpTitle), findsOneWidget);
      expect(find.text('تأكيد كلمة المرور'), findsOneWidget);
    });
  }

  testWidgets('«إنشاء حساب بهذا الرقم» داخل صفحة الرقم ويرسل الرمز له',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(await _wrap(const LoginScreen()));
    await tester.tap(find.text('إنشاء حساب بهذا الرقم'));
    await tester.pump();
    expect(find.text('أدخل رقم هاتفك.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '791234567');
    await tester.tap(find.text('إنشاء حساب بهذا الرقم'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('تحقق من رقمك'), findsOneWidget);
    expect(find.textContaining('+962791234567', findRichText: true),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox());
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
      await _wrap(const LoginScreen(mode: AuthMode.signIn)),
    );

    expect(find.text('ليس لديك حساب؟'), findsOneWidget);
    await tester.ensureVisible(find.widgetWithText(TextButton, 'إنشاء حساب'));
    await tester.pump();
    await tester.tap(find.widgetWithText(TextButton, 'إنشاء حساب'));
    await tester.pumpAndSettle();

    // المسار الموحّد: الرقم الجديد ينشئ حساباً والمسجّل يدخل حسابه.
    expect(find.text('إنشاء حساب بهذا الرقم'), findsOneWidget);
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

  // الدخول بالهاتف بلا كلمة مرور، فرابط الاستعادة موجود في شاشة البريد فقط.
  testWidgets('شاشة الهاتف لا تعرض «نسيت كلمة المرور»', (tester) async {
    await tester.pumpWidget(
      await _wrap(const LoginScreen(mode: AuthMode.signIn)),
    );
    expect(find.text('نسيت كلمة المرور؟'), findsNothing);

    await tester.pumpWidget(
      await _wrap(const LoginScreen(mode: AuthMode.signUp)),
    );
    expect(find.text('نسيت كلمة المرور؟'), findsNothing);
  });

  testWidgets('رابط الاستعادة من شاشة البريد يفتح اختيار الطريقة',
      (tester) async {
    await tester.pumpWidget(await _wrap(const EmailLoginScreen()));

    await tester.ensureVisible(find.text('نسيت كلمة المرور؟'));
    await tester.pump();
    await tester.tap(find.text('نسيت كلمة المرور؟'));
    await tester.pumpAndSettle();

    expect(find.text('بالبريد الإلكتروني'), findsOneWidget);
    expect(find.text('برقم الهاتف'), findsOneWidget);
  });

  testWidgets('استعادة كلمة المرور تسأل عن طريقة التسجيل أولاً', (tester) async {
    await tester.pumpWidget(await _wrap(const ForgotPasswordScreen()));

    expect(find.text('بالبريد الإلكتروني'), findsOneWidget);
    expect(find.text('برقم الهاتف'), findsOneWidget);
    // لا يظهر نموذج البريد قبل الاختيار.
    expect(find.text('إرسال رابط الاستعادة'), findsNothing);
  });

  testWidgets('اختيار البريد يفتح نموذج إرسال الرابط', (tester) async {
    await tester.pumpWidget(await _wrap(const ForgotPasswordScreen()));

    await tester.tap(find.text('بالبريد الإلكتروني'));
    await tester.pumpAndSettle();

    expect(find.text('إرسال رابط الاستعادة'), findsOneWidget);
  });

  testWidgets('اختيار الهاتف يوضّح عدم وجود كلمة مرور', (tester) async {
    await tester.pumpWidget(await _wrap(const ForgotPasswordScreen()));

    await tester.tap(find.text('برقم الهاتف'));
    await tester.pumpAndSettle();

    expect(find.text('حسابك لا يحتاج كلمة مرور'), findsOneWidget);
    expect(find.text('الدخول برمز التحقق'), findsOneWidget);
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
    await container.read(phoneAuthControllerProvider.notifier).verifyOtp('1');
    expect(container.read(phoneAuthControllerProvider).hasError, isTrue);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('ar'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: LoginScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(container.read(phoneAuthControllerProvider).hasError, isFalse);
  });
}
