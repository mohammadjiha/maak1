import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:maak/src/features/orders/application/live_location.dart';
import 'package:maak/src/features/orders/domain/order.dart';

void main() {
  const amman = LatLng(31.9500, 35.9100);
  final t0 = DateTime(2026, 12, 4, 20);

  group('LiveLocationThrottle', () {
    test('أول قراءة تُرسل دائماً', () {
      expect(LiveLocationThrottle().shouldSend(amman, t0), isTrue);
    });

    test('لا أكثر من كتابة في الثانية حتى مع حركة', () {
      final th = LiveLocationThrottle()..shouldSend(amman, t0);
      final moved = const Distance().offset(amman, 20, 90);
      expect(
        th.shouldSend(moved, t0.add(const Duration(milliseconds: 400))),
        isFalse,
      );
      expect(th.shouldSend(moved, t0.add(const Duration(seconds: 1))), isTrue);
    });

    test('المركبة الواقفة لا تكتب إلا نبضاً كل 20 ثانية', () {
      final th = LiveLocationThrottle()..shouldSend(amman, t0);
      final jitter = const Distance().offset(amman, 2, 0);
      expect(
        th.shouldSend(jitter, t0.add(const Duration(seconds: 5))),
        isFalse,
      );
      expect(
        th.shouldSend(jitter, t0.add(const Duration(seconds: 20))),
        isTrue,
      );
    });

    test('reset يعيد البدء فيُرسل فوراً', () {
      final th = LiveLocationThrottle()..shouldSend(amman, t0);
      th.reset();
      expect(th.shouldSend(amman, t0), isTrue);
    });
  });

  group('التقدير للأمام', () {
    test('بسرعة 10 م/ث شرقاً لثانية يتقدّم ~10م شرقاً', () {
      final p = LiveLocationPolicy.projectAhead(
        amman,
        speed: 10,
        heading: 90,
        seconds: 1,
      );
      expect(const Distance().as(LengthUnit.Meter, amman, p), closeTo(10, 0.5));
      expect(p.longitude, greaterThan(amman.longitude));
    });

    test('الواقفة أو بلا اتجاه لا تتحرّك', () {
      expect(
        LiveLocationPolicy.projectAhead(
          amman,
          speed: 0.5,
          heading: 90,
          seconds: 1,
        ),
        amman,
      );
      expect(
        LiveLocationPolicy.projectAhead(
          amman,
          speed: 10,
          heading: -1,
          seconds: 1,
        ),
        amman,
      );
    });

    test('لا يتجاوز التقدير ثانيتين ونصف مهما طال الانقطاع', () {
      expect(LiveLocationPolicy.leadMeters(10, 10), 25);
      expect(LiveLocationPolicy.leadMeters(null, 1), 0);
    });
  });

  test('السرعة والاتجاه تُقرأ من وثيقة الطلب', () {
    final o = Order.fromMap('o1', {
      'customerId': 'c',
      'stationId': 's',
      'driverLocation': {
        'lat': 31.95,
        'lng': 35.91,
        'speed': 8.5,
        'heading': 270,
      },
    });
    expect(o.driverSpeed, 8.5);
    expect(o.driverHeading, 270);
    expect(o.toMap()['driverLocation'], {
      'lat': 31.95,
      'lng': 35.91,
      'speed': 8.5,
      'heading': 270.0,
    });
  });
}
