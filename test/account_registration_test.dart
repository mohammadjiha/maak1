// التسجيل بالبريد وكلمة المرور فقط، والرقم في الملف للتواصل لا للدخول.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/account_type/domain/account_type.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/auth/application/email_auth_controller.dart';
import 'package:maak/src/features/auth/data/auth_repository.dart';
import 'package:maak/src/features/auth/presentation/widgets/phone_field.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:maak/src/features/profile/application/profile_form_controller.dart';
import 'package:maak/src/features/profile/application/profile_providers.dart';
import 'package:maak/src/features/profile/data/profile_repository.dart';
import 'package:maak/src/features/profile/presentation/profile_completion_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _uid = 'dev-user';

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
    test('التسجيل بالبريد وكلمة المرور فقط: ${type.id}', () async {
      final c = container();
      expect(
        await c
            .read(emailAuthControllerProvider.notifier)
            .register(email: 'a@x.com', password: 'secret1'),
        isTrue,
      );
      expect(
        await c.read(profileFormControllerProvider.notifier).submit(
              fullName: 'مستخدم جديد',
              accountType: type,
              city: 'عمّان',
              district: 'القصبة',
              region: 'أ',
              email: auth.currentUserEmail!,
            ),
        isTrue,
      );
      final stored = (await profiles.fetch(_uid))!;
      expect(stored.accountType, type);
      expect(stored.phone, isEmpty);
    });
  }

  test('ضغطتان على الدخول أو التسجيل: طلب واحد فقط', () async {
    final c = container();
    final ctrl = c.read(emailAuthControllerProvider.notifier);
    final results = await Future.wait([
      ctrl.register(email: 'a@x.com', password: 'secret1'),
      ctrl.register(email: 'a@x.com', password: 'secret1'),
    ]);
    expect(results, [true, false]);
    expect(c.read(emailAuthControllerProvider).hasError, isFalse);
  });

  test('كلمة خاطئة ثم صحيحة: يدخل بعد التصحيح', () async {
    await auth.registerWithEmail(email: 'a@x.com', password: 'secret1');
    await auth.signOut();
    final c = container();
    final ctrl = c.read(emailAuthControllerProvider.notifier);
    expect(await ctrl.signIn(email: 'a@x.com', password: 'wrong-1'), isFalse);
    expect(auth.currentUserId, isNull);
    expect(await ctrl.signIn(email: 'a@x.com', password: 'secret1'), isTrue);
  });

  testWidgets('حساب البريد: رقم التواصل اختياري ولا يطلب رمزاً', (tester) async {
    await tester.runAsync(
        () => auth.registerWithEmail(email: 'a@x.com', password: 'secret1'));
    await pumpCompletion(tester);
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
}
