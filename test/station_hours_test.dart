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
}
