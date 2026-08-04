import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/profile/domain/jordan_places.dart';
import 'package:maak/src/features/stations/data/station_repository.dart';
import 'package:maak/src/features/stations/domain/station.dart';

void main() {
  group('أماكن الأردن', () {
    test('اثنتا عشرة محافظة، وكل واحدة لها ألوية وتجمّعات', () {
      expect(jordanGovernorates.length, 12);

      for (final governorate in jordanGovernorates) {
        final districts = jordanPlaces[governorate]!;
        expect(districts, isNotEmpty, reason: governorate);

        for (final entry in districts.entries) {
          expect(
            entry.value,
            isNotEmpty,
            reason: 'اللواء ${entry.key} في $governorate بلا تجمّعات',
          );
        }
      }
    });

    test('كل محافظة معروضة لها مركز إحداثيات', () {
      for (final governorate in jordanGovernorates) {
        expect(jordanCityCenters[governorate], isNotNull, reason: governorate);
      }
    });

    test('المراكز داخل حدود الأردن', () {
      for (final entry in jordanCityCenters.entries) {
        expect(entry.value.lat, inInclusiveRange(29.1, 33.4), reason: entry.key);
        expect(entry.value.lng, inInclusiveRange(34.9, 39.4), reason: entry.key);
      }
    });

    test('لا تكرار لاسم تجمّع داخل اللواء الواحد', () {
      for (final districts in jordanPlaces.values) {
        for (final entry in districts.entries) {
          expect(
            entry.value.toSet().length,
            entry.value.length,
            reason: 'تكرار في ${entry.key}',
          );
        }
      }
    });

    test('الأسماء السابقة تبقى مدعومة لمن سجّل قبل التغيير', () {
      expect(jordanCityCenters['عمّان'], isNotNull);
      expect(jordanCityCenters['السلط'], isNotNull);
    });
  });

  group('Station', () {
    test('يقرأ كل الحقول من Firestore', () {
      final station = Station.fromMap('s1', {
        'name': 'محطة تجريبية',
        'city': 'عمّان',
        'region': 'غرب عمّان',
        'location': {'lat': 31.98, 'lng': 35.86},
        'rating': 4.5,
        'ratingCount': 20,
        'deliveryFee': 2,
        'minOrderGallons': 3,
        'etaMinFrom': 40,
        'etaMinTo': 50,
        'isOpen': true,
        'isVerified': true,
      });

      expect(station.name, 'محطة تجريبية');
      expect(station.latitude, 31.98);
      expect(station.rating, 4.5);
      expect(station.isFreeDelivery, isFalse);
      expect(station.isOpen, isTrue);
    });

    test('يتحمّل وثيقة ناقصة الحقول بلا انهيار', () {
      final station = Station.fromMap('s2', {});

      expect(station.name, isEmpty);
      expect(station.rating, 0);
      expect(station.isOpen, isFalse);
      expect(station.isFreeDelivery, isTrue);
    });

    test('رسوم صفر تعني توصيلاً مجانياً', () {
      final free = Station.fromMap('s3', {'deliveryFee': 0});
      expect(free.isFreeDelivery, isTrue);
    });
  });

  group('حساب المسافة', () {
    test('المسافة صفر من نفس النقطة', () {
      final station = demoStations.first;
      expect(
        station.distanceKmFrom(station.latitude, station.longitude),
        closeTo(0, 0.001),
      );
    });

    test('تطابق المسافة المعروفة بين وسط عمّان وشمالها', () {
      // النقاء في شمال عمّان، والمرجع وسط البلد: نحو 8 كم.
      final naqaa = demoStations.firstWhere((s) => s.id == 'naqaa');
      final distance = naqaa.distanceKmFrom(31.9515, 35.9239);

      expect(distance, greaterThan(6));
      expect(distance, lessThan(11));
    });

    test('المسافة متماثلة في الاتجاهين', () {
      final a = demoStations[0];
      final b = demoStations[1];

      expect(
        a.distanceKmFrom(b.latitude, b.longitude),
        closeTo(b.distanceKmFrom(a.latitude, a.longitude), 0.001),
      );
    });
  });
}
