import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/stations/domain/station.dart';

// المرجع: وسط عمّان. خطوط العرض تبعد المحطات تدريجياً شمالاً.
const _lat = 31.95;
const _lng = 35.92;

Station _s(
  String id, {
  double km = 1,
  double rating = 4,
  int ratingCount = 10,
  double fee = 1,
  bool open = true,
  String name = 'محطة',
  String region = '',
}) =>
    Station(
      id: id,
      name: name,
      city: 'العاصمة',
      region: region,
      latitude: _lat + km / 111.0,
      longitude: _lng,
      rating: rating,
      ratingCount: ratingCount,
      deliveryFee: fee,
      minOrderGallons: 1,
      etaMinFrom: 20,
      etaMinTo: 30,
      isOpen: open,
      isVerified: true,
    );

List<String> _ids(List<Station> l) => [for (final s in l) s.id];

void main() {
  group('ترتيب المحطات', () {
    test('الأقرب يرتّب بالمسافة', () {
      final r = sortStations(
          [_s('c', km: 9), _s('a', km: 1), _s('b', km: 4)],
          StationSort.nearest, _lat, _lng);
      expect(_ids(r), ['a', 'b', 'c']);
    });

    test('المغلقة تتأخر في كل ترتيب', () {
      final stations = [
        _s('closedNear', km: 0.5, rating: 5, fee: 0, open: false),
        _s('open', km: 5, rating: 3, fee: 2),
      ];
      for (final sort in StationSort.values) {
        expect(sortStations(stations, sort, _lat, _lng).first.id, 'open',
            reason: sort.name);
      }
    });

    test('الأعلى تقييماً: عند التساوي الأكثر تقييمات ثم الأقرب', () {
      final r = sortStations([
        _s('few', rating: 4.8, ratingCount: 2, km: 1),
        _s('top', rating: 4.9, ratingCount: 5, km: 9),
        _s('many', rating: 4.8, ratingCount: 120, km: 7),
        _s('manyNear', rating: 4.8, ratingCount: 120, km: 2),
      ], StationSort.topRated, _lat, _lng);
      expect(_ids(r), ['top', 'manyNear', 'many', 'few']);
    });

    test('توصيل أرخص: عند تساوي الرسوم يتقدّم الأقرب', () {
      final r = sortStations([
        _s('freeFar', fee: 0, km: 8),
        _s('paid', fee: 1, km: 1),
        _s('freeNear', fee: 0, km: 3),
      ], StationSort.cheapest, _lat, _lng);
      expect(_ids(r), ['freeNear', 'freeFar', 'paid']);
    });
  });

  group('البحث', () {
    final amal = _s('a', name: 'محطة الأمل للمياه', region: 'صويلح');

    test('يتجاهل الهمزة والتاء المربوطة', () {
      expect(stationMatchesQuery(amal, 'محطه الامل'), isTrue);
      expect(stationMatchesQuery(amal, 'الأمل'), isTrue);
    });

    test('الكلمات بأي ترتيب بين الاسم والمنطقة', () {
      expect(stationMatchesQuery(amal, 'صويلح الامل'), isTrue);
      expect(stationMatchesQuery(amal, 'الامل مرج'), isFalse);
    });

    test('الأحرف اللاتينية بلا حساسية لحالتها، والفراغ يطابق الكل', () {
      expect(stationMatchesQuery(_s('b', name: 'Aqua Pure'), 'aqua'), isTrue);
      expect(stationMatchesQuery(amal, '   '), isTrue);
    });
  });
}
