import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/addresses/domain/address.dart';
import 'package:maak/src/features/orders/domain/order.dart';
import 'package:maak/src/features/profile/domain/jordan_place_match.dart';
import 'package:maak/src/features/stations/domain/station.dart';

void main() {
  group('مطابقة المكان مع القوائم الرسمية', () {
    test('اسم مكتوب يدوياً بدون همزة/تشكيل يطابق القائمة', () {
      final p = resolveJordanPlace('اربد', null, null);
      expect(p.city, 'إربد');
    });

    test('عمّان القديمة تتحوّل إلى العاصمة، والمنطقة تستنتج لواءها', () {
      final p = resolveJordanPlace('عمّان', '', 'صويلح');
      expect(p.city, 'العاصمة');
      expect(p.district, 'الجامعة');
      expect(p.region, 'صويلح');
    });

    test('مكان غير معروف يعود فارغاً ليُختار من القائمة', () {
      final p = resolveJordanPlace('مدينة غير موجودة', 'x', 'y');
      expect(p.city, isNull);
      expect(p.district, isNull);
      expect(p.region, isNull);
    });
  });

  group('عنوان المحطة', () {
    const station = Station(
      id: 's1',
      name: 'محطة',
      city: 'العاصمة',
      district: 'الجامعة',
      region: 'صويلح',
      address: 'شارع الملكة رانيا، بجانب المسجد',
      latitude: 32.02,
      longitude: 35.84,
      rating: 0,
      ratingCount: 0,
      deliveryFee: 0,
      minOrderGallons: 0,
      etaMinFrom: 20,
      etaMinTo: 30,
      isOpen: true,
      isVerified: true,
    );

    test('يُحفظ ويُقرأ كما هو (الحقول + الموقع)', () {
      final back = Station.fromMap('s1', station.toMap());
      expect(back.city, station.city);
      expect(back.district, station.district);
      expect(back.region, station.region);
      expect(back.address, station.address);
      expect(back.latitude, station.latitude);
      expect(back.longitude, station.longitude);
    });

    test('العنوان الكامل من الأدق للأعم', () {
      expect(station.fullAddress,
          'شارع الملكة رانيا، بجانب المسجد، صويلح، الجامعة، العاصمة');
    });
  });

  group('عنوان العميل في الطلب', () {
    const address = Address(
      id: 'a1',
      label: 'المنزل',
      city: 'العاصمة',
      district: 'الجامعة',
      region: 'الجبيهة',
      street: 'شارع ياجوز',
      building: '12',
      landmark: 'مقابل المخبز',
      latitude: 32.03,
      longitude: 35.86,
    );

    test('الملخّص يحوي اللواء والمحافظة', () {
      expect(address.summary, contains('الجبيهة، الجامعة، العاصمة'));
    });

    test('بلا رقم بديل يُستخدم رقم الحساب', () {
      expect(address.contactPhone('0790000000'), '0790000000');
      expect(
        Address.fromMap('a', {...address.toMap(), 'phone': '0781111111'})
            .contactPhone('0790000000'),
        '0781111111',
      );
    });

    test('العلامة المميزة والموقع يُحفظان في الطلب', () {
      const order = Order(
        id: 'o1',
        customerId: 'c',
        stationId: 's',
        stationName: 'محطة',
        items: [],
        deliveryFee: 0,
        status: OrderStatus.pending,
        addressLabel: 'المنزل',
        addressSummary: 'x',
        addressPhone: '0790000000',
        addressLandmark: 'مقابل المخبز',
        latitude: 32.03,
        longitude: 35.86,
      );
      final back = Order.fromMap('o1', order.toMap());
      expect(back.addressLandmark, 'مقابل المخبز');
      expect(back.addressPhone, '0790000000');
      expect(back.latitude, 32.03);
      expect(back.longitude, 35.86);
    });
  });
}
