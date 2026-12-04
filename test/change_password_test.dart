import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/auth/data/auth_repository.dart';
import 'package:maak/src/features/auth/domain/auth_failure.dart';
import 'package:maak/src/features/auth/presentation/change_password_screen.dart';

void main() {
  group('تغيير كلمة المرور (نسخة التطوير)', () {
    test('الجديدة تعمل والقديمة تُرفض بعد الخروج', () async {
      final repo = DevAuthRepository();
      await repo.registerWithEmail(email: 'a@b.co', password: 'old-pass');
      expect(repo.hasPassword, isTrue);

      await repo.changePassword(
        currentPassword: 'old-pass',
        newPassword: 'new-pass',
      );
      await repo.signOut();

      await expectLater(
        repo.signInWithEmail(email: 'a@b.co', password: 'old-pass'),
        throwsA(isA<AuthFailure>()),
      );
      await repo.signInWithEmail(email: 'a@b.co', password: 'new-pass');
      expect(repo.currentUserId, isNotNull);
    });

    test('كلمة المرور الحالية الخاطئة تُرفض ولا تتغيّر', () async {
      final repo = DevAuthRepository();
      await repo.registerWithEmail(email: 'a@b.co', password: 'old-pass');
      await expectLater(
        repo.changePassword(currentPassword: 'nope', newPassword: 'new-pass'),
        throwsA(
          isA<AuthFailure>().having(
            (e) => e.message,
            'message',
            contains('الحالية غير صحيحة'),
          ),
        ),
      );
      await repo.signOut();
      await repo.signInWithEmail(email: 'a@b.co', password: 'old-pass');
      expect(repo.currentUserId, isNotNull);
    });

    test('حساب الجوال ما إله كلمة مرور', () async {
      final repo = DevAuthRepository();
      final s = await repo.sendOtp('+962791234567');
      await repo.verifyOtp(
        verificationId: s.verificationId,
        code: DevAuthRepository.devOtpCode,
      );
      expect(repo.hasPassword, isFalse);
      await expectLater(
        repo.changePassword(currentPassword: 'x', newPassword: 'yyyyyy'),
        throwsA(isA<AuthFailure>()),
      );
    });
  });

  testWidgets('الشاشة تتحقق من الحقول وتعرض خطأ كلمة المرور الحالية', (
    tester,
  ) async {
    final repo = DevAuthRepository();
    // نسخة التطوير تنتظر بـ Future.delayed، والوقت داخل testWidgets وهمي.
    await tester.runAsync(
        () => repo.registerWithEmail(email: 'a@b.co', password: 'old-pass'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ChangePasswordScreen(),
          ),
        ),
      ),
    );
    await tester.pump();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'wrong-pass');
    await tester.enterText(fields.at(1), 'new-pass');
    await tester.enterText(fields.at(2), 'other');
    await tester.ensureVisible(find.text('حفظ كلمة المرور'));
    await tester.tap(find.text('حفظ كلمة المرور'));
    await tester.pump();
    expect(find.text('كلمتا المرور غير متطابقتين.'), findsOneWidget);

    await tester.enterText(fields.at(2), 'new-pass');
    await tester.ensureVisible(find.text('حفظ كلمة المرور'));
    await tester.tap(find.text('حفظ كلمة المرور'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('كلمة المرور الحالية غير صحيحة.'), findsOneWidget);
  });
}
