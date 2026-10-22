import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/orders/data/order_repository.dart';
import 'package:maak/src/features/orders/domain/order.dart';

Order _order(OrderStatus status) => Order(
      id: '',
      customerId: 'c1',
      stationId: 's1',
      stationName: 'محطة',
      items: const [
        OrderItem(productId: 'p', name: 'مياه', price: 1, quantity: 1),
      ],
      deliveryFee: 0,
      status: status,
      addressLabel: 'المنزل',
      addressSummary: 'عمّان',
    );

void main() {
  group('انتقالات حالة الطلب عند التزامن', () {
    test('لا تُقبل طلبية ألغاها العميل', () async {
      final repo = DevOrderRepository();
      final id = await repo.place(_order(OrderStatus.pending));
      await repo.cancel(id, by: 'customer');
      expect(
          () => repo.updateStatus(id, OrderStatus.preparing), throwsException);
    });

    test('العميل لا يلغي بعد أن قبلت المحطة', () async {
      final repo = DevOrderRepository();
      final id = await repo.place(_order(OrderStatus.pending));
      await repo.updateStatus(id, OrderStatus.preparing);
      expect(() => repo.cancel(id, by: 'customer'), throwsException);
      // والمحطة تستطيع الإلغاء بسبب.
      await repo.cancel(id, by: 'station', reason: 'نفدت الكمية');
    });

    test('جهازان يُخرجان نفس الطلب: الثاني يُرفض', () async {
      final repo = DevOrderRepository();
      final id = await repo.place(_order(OrderStatus.ready));
      await repo.updateStatus(id, OrderStatus.onTheWay);
      expect(
          () => repo.updateStatus(id, OrderStatus.onTheWay), throwsException);
    });

    test('لا تسليم قبل الوصول ولا وصول لطلب مُسلَّم', () {
      expect(() => checkTransition(OrderStatus.ready, OrderStatus.delivered),
          throwsException);
      expect(() => checkTransition(OrderStatus.delivered, OrderStatus.arrived),
          throwsException);
      checkTransition(OrderStatus.arrived, OrderStatus.delivered);
    });
  });

  group('حجز التوصيل بين أكثر من مندوب', () {
    Order locked(String device, DateTime? at) => Order.fromMap('o1', {
          ..._order(OrderStatus.onTheWay).toMap(),
          'driverDeviceId': device,
          'driverDeviceAt': at?.toIso8601String(),
        });

    test('حجز حيّ من جهاز آخر', () {
      final o = locked('devA', DateTime.now());
      expect(o.lockedByOther('devB'), isTrue);
      expect(o.lockedByOther('devA'), isFalse);
    });

    test('حجز منتهٍ أو فارغ لا يمنع جهازاً آخر', () {
      final stale = locked(
          'devA', DateTime.now().subtract(kDeliveryLockTtl * 2));
      expect(stale.lockedByOther('devB'), isFalse);
      expect(locked('', DateTime.now()).lockedByOther('devB'), isFalse);
    });
  });
}
