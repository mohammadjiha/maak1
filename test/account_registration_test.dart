// حساب البريد وحساب الرقم مستقلان: البريد يُنشأ بكلمة مرور فقط (ورقمه
// للتواصل)، والرقم لا يُنشأ له حساب إلا بعد رمز صحيح.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/account_type/domain/account_type.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/auth/application/phone_auth_controller.dart';
import 'package:maak/src/features/auth/data/auth_repository.dart';
import 'package:maak/src/features/auth/domain/auth_mode.dart';
import 'package:maak/src/features/auth/presentation/widgets/phone_field.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:maak/src/features/profile/application/profile_form_controller.dart';
import 'package:maak/src/features/profile/application/profile_providers.dart';
import 'package:maak/src/features/profile/data/profile_repository.dart';
import 'package:maak/src/features/profile/presentation/profile_completion_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _uid = 'dev-user';
const _phone = '+962791234567';
const _code = DevAuthRepository.devOtpCode;

void main() {
  late DevAuthRepository auth;
  late DevProfileRepository profiles;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    auth = DevAuthRepository();
    profiles = DevProfileRepository();
  });

  ProviderContainer container() {
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      authRepositoryProvider.overrideWithValue(auth),
      profileRepositoryProvider.overrideWithValue(profiles),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  Future<void> pumpCompletion(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container(),
      child: const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: ProfileCompletionScreen(),
        ),
      ),
    ));
    await tester.pump();
  }

  for (final type in AccountType.values) {
    test('التسجيل برقم فقط بلا بريد: ${type.id}', () async {
      final c = container();
      final phone = c.read(phoneAuthControllerProvider.notifier);
      expect(await phone.sendOtp(_phone, mode: AuthMode.auto), isTrue);
      // بلا رمز صحيح لا دخول ولا حساب.
      expect(await phone.verifyOtp('000000'), isFalse);
      expect(auth.currentUserId, isNull);

      expect(await phone.verifyOtp(_code), isTrue);
      expect(auth.hasPassword, isFalse);
      expect(
        await c.read(profileFormControllerProvider.notifier).submit(
              fullName: 'مستخدم جديد',
              accountType: type,
              city: 'عمّان',
              district: 'القصبة',
              region: 'أ',
              phone: auth.currentUserPhone!,
            ),
        isTrue,
      );
      final stored = (await profiles.fetch(_uid))!;
      expect(stored.accountType, type);
      expect(stored.phone, _phone);
      expect(stored.email, isEmpty);
    });
  }

  testWidgets('حساب البريد: رقم التواصل اختياري ولا يطلب رمزاً', (tester) async {
    await tester.runAsync(
        () => auth.registerWithEmail(email: 'a@x.com', password: 'secret1'));
    await pumpCompletion(tester);
    expect(auth.currentUserPhone, isNull);
    expect(find.text('رقم للتواصل (اختياري)'), findsOneWidget);

    // فارغ: لا خطأ عليه. مكتوب خطأ: يُنبَّه.
    await tester.tap(find.text('إنشاء الحساب'));
    await tester.pump();
    expect(find.text('أدخل رقم هاتفك.'), findsNothing);
    await tester.enterText(
      find.descendant(
          of: find.byType(PhoneField), matching: find.byType(TextField)),
      '7912',
    );
    await tester.tap(find.text('إنشاء الحساب'));
    await tester.pump();
    expect(find.textContaining('يجب أن يتكوّن'), findsOneWidget);
  });

  testWidgets('حساب الرقم: لا يُسأل عن رقم تواصل', (tester) async {
    await tester.runAsync(() async {
      final s = await auth.sendOtp(_phone);
      await auth.verifyOtp(verificationId: s.verificationId, code: _code);
    });
    await pumpCompletion(tester);
    expect(find.text('رقم للتواصل (اختياري)'), findsNothing);
  });

  test('الدخول بالبريد بعد حساب رقم على نفس الجهاز لا يحمل رقمه', () async {
    final s = await auth.sendOtp(_phone);
    await auth.verifyOtp(verificationId: s.verificationId, code: _code);
    await auth.signOut();
    await auth.registerWithEmail(email: 'a@x.com', password: 'secret1');
    expect(auth.currentUserPhone, isNull);
  });
}
