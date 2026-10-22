import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/stations/domain/station.dart';

Station _station(Map<String, dynamic> map) => Station.fromMap('s', map);

void main() {
  group('ساعات عمل المحطة', () {
    test('محطة بلا ساعات لا تدّعي أنها محدّدة', () {
      expect(_station({}).hasWorkingHours, isFalse);
      expect(_station({'opensAt': '07:00'}).hasWorkingHours, isFalse);
      expect(_station({'closesAt': '20:00'}).hasWorkingHours, isFalse);
    });

    test('الساعتان معاً تعنيان ساعات محدّدة', () {
      final station = _station({'opensAt': '07:00', 'closesAt': '20:00'});

      expect(station.hasWorkingHours, isTrue);
      expect(station.opensAt, '07:00');
      expect(station.closesAt, '20:00');
    });

    test('تُقرأ بقية حقول صاحب المحطة', () {
      final station = _station({
        'imageUrl': 'https://example.com/a.jpg',
        'phone': '+962790000000',
      });

      expect(station.imageUrl, 'https://example.com/a.jpg');
      expect(station.phone, '+962790000000');
    });
  });

  group('مفتوحة الآن (المفتاح اليدوي + ساعات العمل)', () {
    DateTime at(int h, int m) => DateTime(2026, 10, 22, h, m);

    test('داخل الدوام وخارجه', () {
      final s = _station(
          {'isOpen': true, 'opensAt': '08:00', 'closesAt': '23:00'});
      expect(s.isOpenAt(at(8, 23)), isTrue);
      expect(s.isOpenAt(at(7, 59)), isFalse);
      expect(s.isOpenAt(at(23, 0)), isFalse);
    });

    test('دوام يعبر منتصف الليل', () {
      final s = _station(
          {'isOpen': true, 'opensAt': '18:00', 'closesAt': '02:00'});
      expect(s.isOpenAt(at(23, 30)), isTrue);
      expect(s.isOpenAt(at(1, 0)), isTrue);
      expect(s.isOpenAt(at(12, 0)), isFalse);
    });

    test('الإغلاق اليدوي يغلب الساعات', () {
      final s = _station(
          {'isOpen': false, 'opensAt': '08:00', 'closesAt': '23:00'});
      expect(s.isOpenAt(at(12, 0)), isFalse);
      expect(s.closedManually, isTrue);
    });

    test('بلا ساعات أو بساعات غير صالحة نكتفي بالمفتاح اليدوي', () {
      expect(_station({'isOpen': true}).isOpenAt(at(3, 0)), isTrue);
      expect(
          _station({'isOpen': true, 'opensAt': 'x', 'closesAt': '22:00'})
              .isOpenAt(at(3, 0)),
          isTrue);
    });
  });
}
