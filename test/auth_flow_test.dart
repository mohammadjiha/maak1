import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/auth/data/auth_repository.dart';
import 'package:maak/src/features/auth/presentation/login_screen.dart';
import 'package:maak/src/features/auth/presentation/widgets/phone_field.dart';

Widget _wrap(Widget child) {
  return ProviderScope(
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
      expect(toE164(jordan, '79 123 4567'), '+962791234567');
    });
  });

  group('DevAuthRepository', () {
    test('يرفض الرمز الخاطئ ويقبل الصحيح', () async {
      final repo = DevAuthRepository();
      final id = await repo.sendOtp('+962791234567');

      await expectLater(
        repo.verifyOtp(verificationId: id, code: '000000'),
        throwsA(isA<Exception>()),
      );
      expect(repo.currentUserId, isNull);

      await repo.verifyOtp(
        verificationId: id,
        code: DevAuthRepository.devOtpCode,
      );
      expect(repo.currentUserId, isNotNull);
    });
  });

  testWidgets('شاشة الدخول تُظهر خطأ عند رقم غير مكتمل', (tester) async {
    await tester.pumpWidget(_wrap(const LoginScreen()));

    await tester.enterText(find.byType(TextField), '7912');
    await tester.tap(find.text('إرسال رمز التحقق'));
    await tester.pump();

    expect(find.textContaining('9 أرقام'), findsOneWidget);
  });
}
