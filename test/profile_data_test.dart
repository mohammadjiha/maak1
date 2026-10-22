import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/account_type/domain/account_type.dart';
import 'package:maak/src/features/profile/domain/user_profile.dart';

UserProfile _profile({String photoUrl = '', DateTime? createdAt}) =>
    UserProfile(
      uid: 'u1',
      fullName: 'محمد أحمد',
      email: '',
      phone: '+962790000000',
      accountType: AccountType.customer,
      city: 'إربد',
      district: 'الرمثا',
      region: 'الرمثا',
      photoUrl: photoUrl,
      createdAt: createdAt,
    );

void main() {
  test('حفظ البيانات بلا صورة لا يمحو الصورة المحفوظة', () {
    // الحفظ يتم بـ merge: غياب المفتاح يُبقي القيمة الحالية على الخادم.
    expect(_profile().toMap().containsKey('photoUrl'), isFalse);
    expect(
      _profile(photoUrl: 'https://x/a.jpg').toMap()['photoUrl'],
      'https://x/a.jpg',
    );
  });

  test('تاريخ الإنشاء يُكتب عند وجوده ويُقرأ كما هو', () {
    final at = DateTime.utc(2026, 10, 1, 8);
    final map = _profile(createdAt: at).toMap();
    expect(map['createdAt'], at.toIso8601String());
    expect(UserProfile.fromMap('u1', map).createdAt, at);
    // التعديل اللاحق بلا تاريخ لا يكتب فوق تاريخ الانضمام.
    expect(_profile().toMap().containsKey('createdAt'), isFalse);
  });
}
