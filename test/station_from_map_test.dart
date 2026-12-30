import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/stations/domain/product.dart';
import 'package:maak/src/features/stations/domain/station.dart';

// GHA-01: كل المحطات تُقرأ في قائمة واحدة، فوثيقة واحدة بحقل بنوع خاطئ كانت
// ترمي TypeError وتكسر القائمة عند كل العملاء. القراءة الآن لا ترمي أبداً.
void main() {
  group('Station.fromMap', () {
    test('يقرأ وثيقة صحيحة كما هي', () {
      final s = Station.fromMap('st1', {
        'name': 'محطة النقاء',
        'city': 'العاصمة',
        'location': {'lat': 31.95, 'lng': 35.91},
        'deliveryFee': 1,
        'minOrderGallons': 2,
        'isOpen': true,
        'isVerified': true,
        'rating': 4.5,
        'ratingCount': 3,
      });
      expect(s.name, 'محطة النقاء');
      expect(s.city, 'العاصمة');
      expect(s.latitude, 31.95);
      expect(s.longitude, 35.91);
      expect(s.deliveryFee, 1.0);
      expect(s.minOrderGallons, 2);
      expect(s.isOpen, isTrue);
      expect(s.isVerified, isTrue);
      expect(s.ratingCount, 3);
    });

    test('أنواع خاطئة في كل حقل لا ترمي وتُعامل كغائبة', () {
      final bad = <String, dynamic>{
        'name': 5,
        'city': {'x': 1},
        'region': ['a'],
        'district': true,
        'address': 7,
        'location': {'lat': 'abc', 'lng': null},
        'rating': 'five',
        'ratingCount': '3',
        'deliveryFee': '1',
        'minOrderGallons': 2.5,
        'maxOrderUnits': 'x',
        'minOrderSubtotal': false,
        'maxOrderSubtotal': [],
        'etaMinFrom': double.nan,
        'etaMinTo': double.infinity,
        'isOpen': 'yes',
        'isVerified': 1,
        'imageUrl': 3,
        'logoUrl': {},
        'description': 0,
        'opensAt': 8,
        'closesAt': 22,
        'phone': 790000000,
        'ownerId': 1,
        'blocked': 'no',
        'deleted': 'yes',
        'reviewStatus': 1,
        'reviewNote': 2,
        'ownerEmailVerified': 'true',
      };
      final s = Station.fromMap('bad', bad);
      expect(s.name, '');
      expect(s.city, '');
      expect(s.latitude, 0);
      expect(s.longitude, 0);
      expect(s.rating, 0);
      expect(s.deliveryFee, 0);
      expect(s.minOrderGallons, 2);
      expect(s.etaMinFrom, 0);
      expect(s.etaMinTo, 0);
      expect(s.isOpen, isFalse);
      expect(s.isVerified, isFalse);
      expect(s.blocked, isFalse);
      expect(s.phone, '');
    });

    test('الموقع نص بدل خريطة لا يرمي', () {
      final s = Station.fromMap('x', {'location': 'عمّان'});
      expect(s.hasLocation, isFalse);
    });

    test('قائمة فيها وثيقة تالفة تعرض الباقي', () {
      final docs = <String, Map<String, dynamic>>{
        'a': {
          'name': 'أ',
          'location': {'lat': 31.9, 'lng': 35.9},
        },
        'bad': {
          'name': 'تالفة',
          'location': {'lat': 'abc'},
          'city': 5,
        },
        'b': {'name': 'ب'},
      };
      final list = [
        for (final e in docs.entries) Station.fromMap(e.key, e.value),
      ];
      expect(list.map((s) => s.id), ['a', 'bad', 'b']);
      expect(list.first.latitude, 31.9);
    });
  });

  group('Product.fromMap', () {
    test('أنواع خاطئة لا ترمي', () {
      final p = Product.fromMap('p', {
        'name': 1,
        'price': '1.5',
        'category': 3,
        'isAvailable': 'yes',
        'packageSize': 'big',
        'sizeUnit': 18,
        'published': 0,
        'minQuantity': 'x',
        'maxQuantity': 9999,
      });
      expect(p.name, '');
      expect(p.price, 0);
      expect(p.isAvailable, isTrue);
      expect(p.sizeUnit, 'لتر');
      expect(p.published, isTrue);
      expect(p.minQuantity, 1);
      expect(p.maxQuantity, 500);
    });

    test('يقرأ منتجاً صحيحاً', () {
      final p = Product.fromMap('p', {
        'name': 'جالون',
        'price': 2,
        'category': 'gallon',
        'isAvailable': false,
        'minQuantity': 2,
        'maxQuantity': 10,
      });
      expect(p.name, 'جالون');
      expect(p.price, 2.0);
      expect(p.isAvailable, isFalse);
      expect(p.minQuantity, 2);
      expect(p.maxQuantity, 10);
    });
  });
}
