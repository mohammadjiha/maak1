import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/orders/data/order_repository.dart';
import 'package:maak/src/features/orders/domain/order.dart';

const _items = [
  OrderItem(productId: 'g5', name: 'جالون 5 لتر', price: 1.5, quantity: 3),
  OrderItem(productId: 'c330', name: 'كرتونة', price: 2.5, quantity: 2),
];

const _order = Order(
  id: '',
  customerId: 'u1',
  stationId: 's1',
  stationName: 'محطة الصفا',
  items: _items,
  deliveryFee: 1.5,
  status: OrderStatus.pending,
  addressLabel: 'المنزل',
  addressSummary: 'شارع الملك فيصل، مبنى 32 — زهران، العاصمة',
);

void main() {
  group('حساب الطلب', () {
    test('المجموع الفرعي والإجمالي', () {
      expect(_order.subtotal, closeTo(9.5, 0.001)); // 4.5 + 5.0
      expect(_order.total, closeTo(11.0, 0.001)); // + 1.5 توصيل
      expect(_order.itemCount, 5);
    });

    test('طلب بلا أصناف مجموعه رسوم التوصيل فقط', () {
      final empty = Order.fromMap('o1', {..._order.toMap(), 'items': []});
      expect(empty.subtotal, 0);
      expect(empty.total, closeTo(1.5, 0.001));
    });
  });

  group('وقت انتهاء الطلب', () {
    test('يؤخذ من آخر حدث للحالة الحالية في السجل', () {
      final created = DateTime.utc(2026, 9, 1);
      final delivered = DateTime.utc(2026, 10, 22, 8);
      final order = _order.copyWith(
        status: OrderStatus.delivered,
        createdAt: created,
        statusHistory: [
          OrderStatusEvent(status: OrderStatus.pending, at: created),
          OrderStatusEvent(status: OrderStatus.delivered, at: delivered),
        ],
      );
      expect(order.finishedAt, delivered);
    });

    test('يرجع لوقت الإنشاء إن خلا السجل', () {
      final created = DateTime.utc(2026, 9, 1);
      final order =
          _order.copyWith(status: OrderStatus.cancelled, createdAt: created);
      expect(order.finishedAt, created);
    });
  });

  group('حفظ الطلب وقراءته', () {
    test('لا يفقد حقلاً بين الكتابة والقراءة', () {
      final restored = Order.fromMap('o1', _order.toMap());

      expect(restored.stationName, 'محطة الصفا');
      expect(restored.items.length, 2);
      expect(restored.items.first.name, 'جالون 5 لتر');
      expect(restored.addressSummary, contains('زهران'));
      expect(restored.status, OrderStatus.pending);
      expect(restored.total, closeTo(11.0, 0.001));
    });

    test('الأسعار والعنوان نسخة مثبّتة لا إشارة', () {
      // تغيّر سعر المنتج لاحقاً يجب ألا يمسّ طلباً مُرسلاً.
      final map = _order.toMap();
      final items = map['items'] as List;

      expect((items.first as Map)['price'], 1.5);
      expect(map['addressSummary'], contains('شارع الملك فيصل'));
      expect(map.containsKey('addressId'), isFalse);
    });

    test('حالة غير معروفة تعود إلى قيد المراجعة', () {
      final restored = Order.fromMap('o1', {'status': 'ghost'});
      expect(restored.status, OrderStatus.pending);
    });
  });

  group('حالات الطلب', () {
    test('الحالات الجارية تُميّز عن المنتهية', () {
      expect(OrderStatus.pending.isOpen, isTrue);
      expect(OrderStatus.preparing.isOpen, isTrue);
      expect(OrderStatus.onTheWay.isOpen, isTrue);
      expect(OrderStatus.delivered.isOpen, isFalse);
      expect(OrderStatus.cancelled.isOpen, isFalse);
    });
  });

  group('DevOrderRepository', () {
    test('يرسل الطلب ويظهر في قائمة صاحبه فقط', () async {
      final repository = DevOrderRepository();
      await repository.place(_order);

      final mine = await repository.watchForCustomer('u1').first;
      final others = await repository.watchForCustomer('u2').first;

      expect(mine.length, 1);
      expect(others, isEmpty);
    });

    test('الإلغاء يغيّر الحالة دون حذف الطلب', () async {
      final repository = DevOrderRepository();
      final id = await repository.place(_order);

      await repository.cancel(id, by: 'customer', reason: 'ألغاه العميل');
      final orders = await repository.watchForCustomer('u1').first;

      expect(orders.length, 1);
      expect(orders.first.status, OrderStatus.cancelled);
      // يُسجَّل من ألغى ولماذا، ويُضاف الإلغاء لسجل الحالات.
      expect(orders.first.cancelledBy, 'customer');
      expect(orders.first.cancelReason, 'ألغاه العميل');
      expect(orders.first.statusHistory.last.status, OrderStatus.cancelled);
    });

    test('المحطة تؤكّد التسليم فيُسجَّل أنها من أكّدت', () async {
      final repository = DevOrderRepository();
      // التسليم يأتي بعد وصول المركبة فقط.
      final id = await repository
          .place(_order.copyWith(status: OrderStatus.arrived));

      await repository.markDelivered(id, by: 'station');
      final orders = await repository.watchForCustomer('u1').first;

      expect(orders.first.status, OrderStatus.delivered);
      expect(orders.first.deliveredBy, 'station');
    });
  });

  group('generateOrderNumber', () {
    test('بصيغة GH-يوم-رموز وبلا أحرف ملتبسة', () {
      final n = generateOrderNumber(DateTime(2026, 10, 9));
      expect(n, matches(RegExp(r'^GH-261009-[A-HJ-NP-Z2-9]{4}$')));
    });
  });
}
