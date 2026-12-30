import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/orders/domain/order.dart';
import 'package:maak/src/features/subscriptions/domain/commission.dart';

Order _o(
  String id,
  String station,
  double total, {
  OrderStatus status = OrderStatus.delivered,
  bool isTest = false,
  Object? commissionAmount,
}) =>
    Order.fromMap(id, {
      'customerId': 'c',
      'stationId': station,
      'stationName': station,
      'status': status.name,
      'items': [
        {'productId': 'p', 'name': 'جالون', 'price': total, 'quantity': 1},
      ],
      'deliveryFee': 0,
      if (isTest) 'isTest': true,
      if (commissionAmount != null) 'commissionAmount': commissionAmount,
    });

void main() {
  group('resolveCommissionRate', () {
    test('نسبة المحطة أولاً ثم المنصّة ثم 10%', () {
      expect(resolveCommissionRate(0.05, 12), 0.05);
      expect(resolveCommissionRate(null, 12), closeTo(0.12, 1e-9));
      expect(resolveCommissionRate(0, 12), closeTo(0.12, 1e-9));
      expect(resolveCommissionRate(null, null), kDefaultCommissionRate);
      expect(resolveCommissionRate('0.5', -1), kDefaultCommissionRate);
      expect(resolveCommissionRate(5, 500), kDefaultCommissionRate);
    });
  });

  group('deliveredCommission', () {
    test('لقطة الطلب تُقدَّم على النسبة الحالية (GHA-05)', () {
      final orders = [
        _o('a', 's', 100, commissionAmount: 10),
        _o('b', 's', 40, commissionAmount: 2),
        _o('old', 's', 30), // سُلّم قبل اللقطة
      ];
      final r = deliveredCommission(orders, 0.05);
      expect(r.sales, 170);
      expect(r.commission, closeTo(10 + 2 + 1.5, 1e-9));
      expect(r.orders, 3);
    });

    test('التجريبي وغير الموصَّل لا يدخلان', () {
      final r = deliveredCommission([
        _o('a', 's', 10, commissionAmount: 1),
        _o('t', 's', 500, isTest: true),
        _o('c', 's', 70, status: OrderStatus.cancelled),
        _o('p', 's', 70, status: OrderStatus.pending),
      ], 0.1);
      expect(r.commission, 1);
      expect(r.sales, 10);
    });

    test('لقطة بقيمة غير رقمية تُعامل كغائبة', () {
      final r = deliveredCommission([_o('a', 's', 20, commissionAmount: 'x')], 0.1);
      expect(r.commission, closeTo(2, 1e-9));
    });

    // GHA-02: الدين من كل الطلبات الموصَّلة، لا من عيّنة «آخر 300 طلب». محطة
    // لها 200 طلب قديم و300 طلب حديث في محطات أخرى: دينها كامل.
    test('الدين لا ينقص بزيادة طلبات المنصّة', () {
      final old = [for (var i = 0; i < 200; i++) _o('old$i', 'A', 10)];
      final others = [for (var i = 0; i < 300; i++) _o('n$i', 'B', 10)];
      final all = [...old, ...others];
      final forA = deliveredCommission(all.where((o) => o.stationId == 'A'), 0.1);
      expect(forA.commission, closeTo(200, 1e-6));
      expect(commissionDebt(forA.commission, 150), closeTo(50, 1e-6));
      // نفس المدخلات = نفس الرقم في لوحة المشرف وتطبيق صاحب المحطة.
      final ownerView = deliveredCommission(old, 0.1);
      expect(ownerView.commission, forA.commission);
    });

    test('الدين لا يقل عن صفر', () {
      expect(commissionDebt(10, 25), 0);
    });
  });
}
