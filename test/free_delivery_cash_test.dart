// قرارات صاحب المشروع: «توصيل مجاني» اختيار المحطة لكل منتج ويغيّر الفاتورة،
// والنقد يؤكّد استلامه المندوب أو صاحب المحطة.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/addresses/domain/address.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/auth/data/auth_repository.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:maak/src/features/orders/application/order_providers.dart';
import 'package:maak/src/features/orders/data/order_repository.dart';
import 'package:maak/src/features/orders/domain/order.dart';
import 'package:maak/src/features/orders/presentation/edit_order_screen.dart';
import 'package:maak/src/features/orders/presentation/widgets/cash_confirm.dart';
import 'package:maak/src/features/stations/application/cart_providers.dart';
import 'package:maak/src/features/stations/application/station_providers.dart';
import 'package:maak/src/features/stations/data/station_repository.dart';
import 'package:maak/src/features/stations/domain/order_limits.dart';
import 'package:maak/src/features/stations/domain/product.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _address = Address(
  id: 'a1',
  label: 'المنزل',
  city: 'العاصمة',
  district: 'قصبة عمان',
  region: 'زهران',
  phone: '0791234567',
  latitude: 31.95,
  longitude: 35.9,
);

final _station = demoStations
    .firstWhere((s) => s.id == 'naqaa')
    .copyWith(opensAt: '', closesAt: '', deliveryFee: 1.0);
final Product _paid = demoProducts[0].copyWith(freeShipping: false);
final Product _free = demoProducts[1].copyWith(freeShipping: true);

const _delivered = Order(
  id: 'o1',
  customerId: 'c1',
  stationId: 's1',
  stationName: 'محطة',
  items: [OrderItem(productId: 'p', name: 'مياه', price: 2, quantity: 2)],
  deliveryFee: 1,
  status: OrderStatus.delivered,
  addressLabel: 'المنزل',
  addressSummary: 'عمّان',
);

class _Orders extends DevOrderRepository {
  final confirmed = <String>[];

  @override
  Future<void> confirmCash(String orderId, {required String by}) async =>
      confirmed.add('$orderId:$by');
}

void main() {
  group('رسوم التوصيل', () {
    test('مجانية فقط حين تكون كل الأصناف كذلك', () {
      expect(orderDeliveryFee(_station, [_free]), 0);
      expect(orderDeliveryFee(_station, [_free, _paid]), 1.0);
      expect(orderDeliveryFee(_station, const []), 1.0);
    });

    test('بعد تعديل الطلب', () {
      expect(editedDeliveryFee(_delivered, _station, [_free]), 0);
      // الرسوم المتفق عليها تبقى ولو غيّرتها المحطة.
      final raised = _station.copyWith(deliveryFee: 3);
      expect(editedDeliveryFee(_delivered, raised, [_paid]), 1);
      // بدأ مجانياً ثم أُضيف صنف برسوم.
      final wasFree = _delivered.copyWith(deliveryFee: 0);
      expect(editedDeliveryFee(wasFree, _station, [_free, _paid]), 1);
    });
  });

  group('إرسال الطلب', () {
    late ProviderContainer c;
    late DevStationRepository stations;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final auth = DevAuthRepository();
      await auth.registerWithEmail(email: 'a@x.com', password: 'secret1');
      stations = DevStationRepository();
      await stations.saveStation(_station.copyWith(minOrderGallons: 0));
      await stations.saveProduct('naqaa', _paid);
      await stations.saveProduct('naqaa', _free);
      c = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authRepositoryProvider.overrideWithValue(auth),
        stationRepositoryProvider.overrideWithValue(stations),
      ]);
    });
    tearDown(() => c.dispose());

    Future<Order?> submit({double? fee}) => c
        .read(placeOrderProvider.notifier)
        .submit(station: _station, address: _address, expectedDeliveryFee: fee);

    test('كل الأصناف مجانية التوصيل: الإجمالي بلا رسوم', () async {
      c.read(cartProvider('naqaa').notifier).setQuantity(_free, 2);
      final order = await submit(fee: 0);
      expect(order?.deliveryFee, 0);
      expect(order?.total, order?.subtotal);
    });

    test('صنف برسوم مع صنف مجاني: رسوم المحطة', () async {
      c.read(cartProvider('naqaa').notifier)
        ..setQuantity(_free, 1)
        ..setQuantity(_paid, 1);
      expect((await submit(fee: 1))?.deliveryFee, 1);
    });

    test('أوقفت المحطة المجاني قبل التأكيد: لا يُرسل بمجموع لم يره العميل',
        () async {
      c.read(cartProvider('naqaa').notifier).setQuantity(_free, 2);
      await stations.saveProduct('naqaa', _free.copyWith(freeShipping: false));
      expect(await submit(fee: 0), isNull);
      expect('${c.read(placeOrderProvider).error}', contains('رسوم التوصيل'));
      // المحاولة التالية بالرسوم الجديدة تنجح.
      expect((await submit(fee: 1))?.deliveryFee, 1);
    });
  });

  group('تأكيد النقد', () {
    test('الطلب يحفظ من استلم النقد', () {
      expect(_delivered.cashPending, isTrue);
      final back = Order.fromMap(
          'o1', _delivered.copyWith(cashConfirmedBy: 'driver').toMap());
      expect(back.cashConfirmedBy, 'driver');
      expect(back.cashPending, isFalse);
      expect(_delivered.copyWith(paymentMethod: PaymentMethod.pos).cashPending,
          isFalse);
    });

    Future<_Orders> pump(WidgetTester tester, Order order) async {
      final orders = _Orders();
      await tester.pumpWidget(ProviderScope(
        overrides: [orderRepositoryProvider.overrideWithValue(orders)],
        child: MaterialApp(
          home: Scaffold(body: CashStatus(order: order, by: 'station')),
        ),
      ));
      return orders;
    }

    testWidgets('زر التأكيد يسجّل المحطة بعد السؤال', (tester) async {
      final orders = await pump(tester, _delivered);
      await tester.tap(find.text('تأكيد الاستلام'));
      await tester.pumpAndSettle();
      expect(orders.confirmed, isEmpty);
      await tester.tap(find.text('نعم، استلمت المبلغ'));
      await tester.pumpAndSettle();
      expect(orders.confirmed, ['o1:station']);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('بعد التأكيد لا زر، ويظهر من استلم', (tester) async {
      await pump(tester, _delivered.copyWith(cashConfirmedBy: 'driver'));
      expect(find.text('النقد: استلمه المندوب'), findsOneWidget);
      expect(find.text('تأكيد الاستلام'), findsNothing);
    });

    testWidgets('طلب بجهاز الدفع: لا شيء عن النقد', (tester) async {
      await pump(tester, _delivered.copyWith(paymentMethod: PaymentMethod.pos));
      expect(find.textContaining('النقد'), findsNothing);
    });
  });
}
