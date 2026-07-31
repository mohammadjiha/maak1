import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/account_type/domain/account_type.dart';
import 'package:maak/src/features/profile/data/profile_repository.dart';
import 'package:maak/src/features/profile/domain/user_profile.dart';

const _profile = UserProfile(
  uid: 'u1',
  fullName: 'محمد أحمد الهندي',
  email: 'a@b.com',
  phone: '+962790000000',
  accountType: AccountType.stationOwner,
  city: 'عمّان',
  region: 'غرب عمّان',
  latitude: 31.95,
  longitude: 35.93,
);

void main() {
  group('UserProfile', () {
    test('يحفظ ويقرأ كل الحقول بلا فقدان', () {
      final restored = UserProfile.fromMap('u1', _profile.toMap());

      expect(restored.fullName, _profile.fullName);
      expect(restored.email, _profile.email);
      expect(restored.phone, _profile.phone);
      expect(restored.accountType, AccountType.stationOwner);
      expect(restored.city, 'عمّان');
      expect(restored.region, 'غرب عمّان');
      expect(restored.latitude, 31.95);
      expect(restored.longitude, 35.93);
    });

    test('يرجع لنوع "عميل" إذا كان نوع الحساب غير معروف', () {
      final restored = UserProfile.fromMap('u1', {'accountType': 'ghost'});
      expect(restored.accountType, AccountType.customer);
    });

    test('لا يكتب حقل الموقع إذا لم يُحدَّد', () {
      const noLocation = UserProfile(
        uid: 'u2',
        fullName: 'سارة علي',
        email: '',
        phone: '+962791111111',
        accountType: AccountType.customer,
        city: 'إربد',
        region: 'الرمثا',
      );
      expect(noLocation.toMap().containsKey('location'), isFalse);
    });
  });

  group('كل مدينة لها مناطق', () {
    test('لا توجد مدينة بقائمة مناطق فارغة', () {
      for (final entry in jordanCities.entries) {
        expect(entry.value, isNotEmpty, reason: 'المدينة ${entry.key}');
      }
    });
  });

  group('DevProfileRepository', () {
    test('يعيد null قبل الحفظ ثم يعيد الملف بعده', () async {
      final repo = DevProfileRepository();
      expect(await repo.fetch('u1'), isNull);

      await repo.save(_profile);
      final fetched = await repo.fetch('u1');

      expect(fetched, isNotNull);
      expect(fetched!.accountType, AccountType.stationOwner);
    });
  });
}
