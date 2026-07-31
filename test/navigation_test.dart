import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/account_type/application/account_type_providers.dart';
import 'package:maak/src/features/account_type/domain/account_type.dart';
import 'package:maak/src/features/account_type/presentation/account_type_screen.dart';
import 'package:maak/src/features/auth/presentation/email_login_screen.dart';
import 'package:maak/src/features/auth/application/phone_auth_controller.dart';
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
  testWidgets('"متابعة" تفتح إنشاء حساب، لا تسجيل الدخول', (tester) async {
    await tester.pumpWidget(await _wrap(const AccountTypeScreen()));

    await tester.tap(find.text('متابعة'));
    await tester.pumpAndSettle();

    expect(find.text('إنشاء حساب جديد'), findsOneWidget);
  });

  testWidgets('"لدي حساب بالفعل" تفتح تسجيل الدخول', (tester) async {
    await tester.pumpWidget(await _wrap(const AccountTypeScreen()));

    await tester.tap(find.text('لدي حساب بالفعل'));
    await tester.pumpAndSettle();

    expect(find.text('تسجيل الدخول'), findsWidgets);
    expect(find.text('إنشاء حساب جديد'), findsNothing);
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
    await tester.pump();
    await tester.tap(find.text('متابعة'));
    await tester.pumpAndSettle();

    expect(container.read(accountTypeProvider), AccountType.stationOwner);
  });

  testWidgets('رابط التبديل ينقل من الدخول إلى إنشاء الحساب', (tester) async {
    await tester.pumpWidget(await _wrap(const LoginScreen()));

    expect(find.text('ليس لديك حساب؟'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'إنشاء حساب'));
    await tester.pumpAndSettle();

    expect(find.text('إنشاء حساب جديد'), findsOneWidget);
    expect(find.text('لديك حساب بالفعل؟'), findsOneWidget);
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
