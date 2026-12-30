// أرقام لوحة المشرف: من كل الطلبات الموصَّلة لا من عيّنة «آخر 300»، و«اليوم»
// بتوقيت الأردن. القيم المتوقعة محسوبة يدوياً.
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/admin/application/admin_providers.dart';
import 'package:maak/src/features/orders/domain/order.dart';
import 'package:maak/src/features/stations/domain/station.dart';

Order _o(String id, OrderStatus status, double price, String created,
        {String? done, bool test = false}) =>
    Order.fromMap(id, {
      'stationId': 's',
      'status': status.name,
      'isTest': test,
      'items': [
        {'productId': 'p', 'name': 'x', 'price': price, 'quantity': 1},
      ],
      'createdAt': created,
      'statusHistory': [
        if (done != null) {'status': status.name, 'at': done},
      ],
    });

void main() {
  // 00:30 يوم 30 كانون الأول في عمّان = 21:30 يوم 29 بتوقيت UTC.
  final now = DateTime.utc(2026, 12, 29, 21, 30);

  test('التداول من كل الموصَّل، والإيراد بيوم التسليم في عمّان', () {
    final old = _o('old', OrderStatus.delivered, 100, '2026-01-01T10:00:00Z',
        done: '2026-01-01T11:00:00Z');
    // أُنشئ أمس (23:50 عمّان) وسُلّم اليوم (00:10 عمّان).
    final late = _o('late', OrderStatus.delivered, 7, '2026-12-29T20:50:00Z',
        done: '2026-12-29T21:10:00Z');
    final open = _o('open', OrderStatus.preparing, 5, '2026-12-29T21:05:00Z');
    final cancelled =
        _o('x', OrderStatus.cancelled, 50, '2026-12-29T21:06:00Z');
    final trial = _o('t', OrderStatus.delivered, 900, '2026-12-29T21:07:00Z',
        done: '2026-12-29T21:08:00Z', test: true);

    // العيّنة لا تحوي الطلب القديم.
    final s = adminOrderStats(
        [late, open, cancelled, trial], [old, late, trial], now);

    expect(s.volume, 112); // 100 + 7 + 5
    expect(s.revenueToday, 7);
    expect(s.ordersToday, 2); // open و x
    expect((s.completed, s.inProgress, s.cancelled), (1, 1, 1));
  });

  test('ساعات العمل بتوقيت الأردن: isOpenNow لا يعتمد على منطقة الجهاز', () {
    final wall = DateTime.now().toUtc().add(const Duration(hours: 3));
    String hhmm(DateTime t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    Station at(Duration from, Duration to) => Station.fromMap('s', {
          'isOpen': true,
          'opensAt': hhmm(wall.add(from)),
          'closesAt': hhmm(wall.add(to)),
        });
    expect(at(const Duration(hours: -1), const Duration(hours: 1)).isOpenNow,
        isTrue);
    expect(at(const Duration(hours: 1), const Duration(hours: 2)).isOpenNow,
        isFalse);
  });
}
