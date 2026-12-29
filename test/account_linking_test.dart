// شخص واحد = حساب واحد: الرقم والبريد يُربطان بنفس الحساب، ولا يُربط أيّهما
// بحسابين.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/account_type/domain/account_type.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/auth/application/phone_auth_controller.dart';
import 'package:maak/src/features/auth/data/auth_repository.dart';
import 'package:maak/src/features/auth/domain/auth_failure.dart';
import 'package:maak/src/features/auth/domain/auth_mode.dart';
import 'package:maak/src/features/auth/presentation/login_methods_screen.dart';
import 'package:maak/src/features/auth/presentation/otp_screen.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:maak/src/features/profile/application/profile_form_controller.dart';
import 'package:maak/src/features/profile/application/profile_providers.dart';
import 'package:maak/src/features/profile/data/profile_repository.dart';
import 'package:maak/src/features/profile/domain/user_profile.dart';
import 'package:maak/src/features/profile/presentation/profile_completion_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _uid = 'dev-user';
const _phone = '+962791234567';
const _code = DevAuthRepository.devOtpCode;

UserProfile _profile({String phone = ''}) => UserProfile(
      uid: _uid,
      fullName: 'صاحب الحساب',
      email: '',
      phone: phone,
      accountType: AccountType.stationOwner,
      city: 'عمّان',
      district: 'القصبة',
      region: 'أ',
    );

/// رقم له حساب سابق في المشروع.
Future<void> _registerPhone(DevAuthRepository auth) async {
  final s = await auth.sendOtp(_phone);
  await auth.verifyOtp(verificationId: s.verificationId, code: _code);
  await auth.signOut();
}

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

  Widget app(Widget home) => ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authRepositoryProvider.overrideWithValue(auth),
          profileRepositoryProvider.overrideWithValue(profiles),
        ],
        child: MaterialApp(
          home: Directionality(textDirection: TextDirection.rtl, child: home),
        ),
      );

  Future<bool> link(ProviderContainer c, {String code = _code}) async {
    final phone = c.read(phoneAuthControllerProvider.notifier);
    expect(await phone.sendOtp(_phone, mode: AuthMode.link), isTrue);
    return phone.verifyOtp(code);
  }

  test('حساب بريد يربط رقمه: نفس الحساب، ويُفهرس الرقم', () async {
    final c = container();
    await auth.registerWithEmail(email: 'a@x.com', password: 'secret1');
    await profiles.save(_profile());

    expect(await link(c), isTrue);
    expect(auth.currentUserId, _uid);
    expect(auth.currentUserPhone, _phone);
    expect(auth.hasPassword, isTrue);
    final stored = (await profiles.fetch(_uid))!;
    expect(stored.phone, _phone);
    expect(stored.accountType, AccountType.stationOwner);
    expect(await c.read(phoneIndexRepositoryProvider).isRegistered(_phone),
        isTrue);
  });

  test('رقم التواصل المكتوب سابقاً لا يُستبدل عند الربط', () async {
    final c = container();
    await auth.registerWithEmail(email: 'a@x.com', password: 'secret1');
    await profiles.save(_profile(phone: '0780000000'));
    expect(await link(c), isTrue);
    expect((await profiles.fetch(_uid))!.phone, '0780000000');
  });

  test('الرمز الخاطئ لا يربط الرقم ولا يخرج المستخدم', () async {
    final c = container();
    await auth.registerWithEmail(email: 'a@x.com', password: 'secret1');
    expect(await link(c, code: '000000'), isFalse);
    expect(auth.currentUserPhone, isNull);
    expect(auth.currentUserId, _uid);
  });

  test('رقم حساب آخر يُرفض، والحساب القائم لا يُحذف للانتقال إليه', () async {
    final c = container();
    await _registerPhone(auth);
    await auth.registerWithEmail(email: 'a@x.com', password: 'secret1');
    await profiles.save(_profile());

    expect(await link(c), isFalse);
    final error = c.read(phoneAuthControllerProvider).error;
    expect(error, isA<AuthFailure>());
    expect((error! as AuthFailure).isLinkedToAnotherAccount, isTrue);

    final opened =
        await c.read(phoneAuthControllerProvider.notifier).openLinkedAccount();
    expect(opened, isNull);
    expect(auth.hasPassword, isTrue);
    expect(await profiles.fetch(_uid), isNotNull);
  });

  test('حساب جوال يضيف بريداً، والبريد المستخدم يُرفض', () async {
    await auth.registerWithEmail(email: 'taken@x.com', password: 'secret1');
    await auth.signOut();
    final s = await auth.sendOtp(_phone);
    await auth.verifyOtp(verificationId: s.verificationId, code: _code);
    await expectLater(
      auth.linkEmail(email: 'taken@x.com', password: 'secret2'),
      throwsA(isA<AuthFailure>()
          .having((e) => e.isEmailAlreadyInUse, 'مستخدم', isTrue)),
    );
    await auth.linkEmail(email: 'new@x.com', password: 'secret2');
    expect(auth.hasPassword, isTrue);
    expect(auth.currentUserPhone, _phone);
  });

  testWidgets('التسجيل بالبريد يطلب تأكيد الرقم قبل إنشاء الحساب',
      (tester) async {
    tester.view.physicalSize = const Size(360, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(
        () => auth.registerWithEmail(email: 'a@x.com', password: 'secret1'));
    await tester.pumpWidget(app(const ProfileCompletionScreen()));
    await tester.pump();
    await tester.tap(find.text('إنشاء الحساب'));
    await tester.pump();
    expect(find.text('أكّد رقم هاتفك أولاً.'), findsOneWidget);
    expect(find.text('عندي حساب سابق بالبريد'), findsNothing);

    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();
    expect(find.text('تأكيد رقم الهاتف'), findsOneWidget);
  });

  testWidgets('رقم له حساب: التسجيل الجديد ينتقل إليه بدل حساب ثانٍ',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late ProviderContainer c;
    await tester.runAsync(() async {
      await _registerPhone(auth);
      await auth.registerWithEmail(email: 'a@x.com', password: 'secret1');
      c = container();
      c.listen(currentProfileProvider, (_, _) {});
      await link(c);
    });
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(
        home: Directionality(
            textDirection: TextDirection.rtl, child: OtpScreen()),
      ),
    ));
    await tester.pump();
    await tester.tap(find.text('الدخول إلى حسابي'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(auth.currentUserPhone, _phone);
    expect(auth.hasPassword, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('طرق الدخول تعرض المربوط وتتيح ربط الناقص', (tester) async {
    await tester.runAsync(
        () => auth.registerWithEmail(email: 'a@x.com', password: 'secret1'));
    await tester.pumpWidget(app(const LoginMethodsScreen()));
    await tester.pump();
    expect(find.text('a@x.com'), findsOneWidget);
    expect(find.text('ربط'), findsOneWidget);
    await tester.tap(find.text('ربط'));
    await tester.pumpAndSettle();
    expect(find.text('إرسال الرمز'), findsOneWidget);
  });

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
}
