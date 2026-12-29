// التحقق من رقم التواصل، ورسائل أخطاء المصادقة.
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/auth/domain/auth_failure.dart';
import 'package:maak/src/features/auth/presentation/widgets/digit_input.dart';
import 'package:maak/src/features/auth/presentation/widgets/phone_field.dart';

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

  test('رمز «يتطلب دخولاً حديثاً» له رسالة عربية ويُعرف من الواجهة', () {
    final failure = AuthFailure.fromCode('requires-recent-login');
    expect(failure.requiresRecentLogin, isTrue);
    expect(failure.message, contains('سجّل الخروج'));
  });
}
