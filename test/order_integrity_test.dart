// سلامة الطلب في التطبيق (تدقيق نظام الطلب): حد الأصناف في السلة، وإعادة
// الإرسال بعد ضياع الرد لا تكرّر الطلب. قواعد الخادم نفسها مختبرة على
// المحاكي في tool/rules_test/order_integrity_test.mjs.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/addresses/domain/address.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/auth/data/auth_repository.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:maak/src/features/orders/application/order_providers.dart';
import 'package:maak/src/features/orders/data/order_repository.dart';
import 'package:maak/src/features/orders/domain/order.dart';
import 'package:maak/src/features/stations/application/cart_providers.dart';
import 'package:maak/src/features/stations/application/station_providers.dart';
import 'package:maak/src/features/stations/data/station_repository.dart';
import 'package:maak/src/features/stations/domain/product.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _address = Address(
  id: 'a1',
  label: 'المنزل',
  city: 'العاصمة',
  district: 'قصبة عمان',
  region: 'زهران',
  street: 'شارع',
  building: '1',
  floor: '',
  apartment: '',
  landmark: '',
  phone: '0791234567',
  latitude: 31.95,
  longitude: 35.9,
);

/// يحفظ الطلب ثم «يضيع الرد» في أول محاولة، كانقطاع الشبكة بعد نجاح الخادم.
class _LostResponseRepository extends DevOrderRepository {
  int calls = 0;
  final ids = <String>{};

  /// false: المحاولة الأولى تفشل قبل أن تصل للخادم (لا رد ولا طلب).
  bool reachServerOnFirstCall = true;

  @override
  Future<String> place(Order order) async {
    calls++;
    if (calls == 1 && !reachServerOnFirstCall) {
      throw Exception('لا يوجد اتصال');
    }
    final id = await super.place(order);
    ids.add(id);
    if (calls == 1) throw Exception('انقطع الاتصال');
    return id;
  }
}

Product _p(String id) => Product(
      id: id,
      name: id,
      description: '',
      price: 1,
      category: ProductCategory.gallon,
      isAvailable: true,
    );

Product _floorP(String id, double fee, {bool available = true}) => Product(
      id: id,
      name: id,
      description: '',
      price: 1,
      category: ProductCategory.gallon,
      isAvailable: true,
      floorDeliveryAvailable: available,
      floorDeliveryFee: fee,
    );

void main() {
  group('رسوم الطابق (مرة للطلب)', () {
    test('أعلى رسوم بين الأصناف التي تدعم الطابق', () {
      final q = floorQuote([
        _floorP('a', 0.5),
        _floorP('b', 1.25),
        _floorP('c', 9, available: false),
      ]);
      expect(q?.productId, 'b');
      expect(q?.fee, 1.25);
    });

    test('لا صنف يدعم الطابق = لا خيار', () {
      expect(floorQuote([_floorP('a', 2, available: false)]), isNull);
    });

    test('الإجمالي يضيف رسوم الطابق مرة واحدة', () {
      const o = Order(
        id: 'x',
        customerId: 'c',
        stationId: 's',
        stationName: 'S',
        items: [
          OrderItem(productId: 'a', name: 'a', price: 0.35, quantity: 4),
          OrderItem(productId: 'b', name: 'b', price: 2.5, quantity: 2),
        ],
        deliveryFee: 0.5,
        status: OrderStatus.pending,
        addressLabel: '',
        addressSummary: '',
        floorNumber: '3',
        floorFee: 0.75,
        floorFeeProductId: 'b',
      );
      expect(o.total, closeTo(6.4 + 0.5 + 0.75, 1e-9));
      final map = o.toMap();
      expect(map['floorFee'], 0.75);
      expect(map['floorFeeProductId'], 'b');
      expect(Order.fromMap('x', map).floorFee, 0.75);
    });
  });

  group('حد السلة', () {
    test('لا يُضاف صنف سابع مختلف، والأصناف الموجودة تبقى قابلة للتعديل', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final cart = c.read(cartProvider('s').notifier);
      for (var i = 0; i < kMaxOrderLines; i++) {
        expect(cart.setQuantity(_p('p$i'), 1), isTrue);
      }
      expect(cart.setQuantity(_p('extra'), 1), isFalse);
      expect(c.read(cartProvider('s')).length, kMaxOrderLines);
      expect(cart.setQuantity(_p('p0'), 3), isTrue);
      expect(cart.quantityOf('p0'), 3);
      expect(cart.setQuantity(_p('p1'), 0), isTrue);
      expect(cart.setQuantity(_p('extra'), 1), isTrue);
    });

    test('الكمية محصورة بين 0 وحد القواعد', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final cart = c.read(cartProvider('s').notifier);
      cart.setQuantity(_p('a'), 100000);
      expect(cart.quantityOf('a'), kMaxLineQuantity);
      cart.setQuantity(_p('a'), -3);
      expect(cart.quantityOf('a'), 0);
    });
  });

  group('إعادة الإرسال', () {
    late ProviderContainer container;
    late _LostResponseRepository orders;
    final station = demoStations
        .firstWhere((s) => s.id == 'naqaa')
        .copyWith(opensAt: '', closesAt: '');

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final auth = DevAuthRepository();
      await auth.registerWithEmail(email: 'a@x.com', password: 'secret1');
      orders = _LostResponseRepository();
      container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authRepositoryProvider.overrideWithValue(auth),
        stationRepositoryProvider.overrideWithValue(DevStationRepository()),
        orderRepositoryProvider.overrideWithValue(orders),
      ]);
    });
    tearDown(() => container.dispose());

    Future<Order?> submit() => container
        .read(placeOrderProvider.notifier)
        .submit(station: station, address: _address);

    test('ضياع الرد ثم إعادة المحاولة: طلب واحد بنفس المعرّف والرقم', () async {
      container
          .read(cartProvider(station.id).notifier)
          .setQuantity(demoProducts[0], 5);

      final first = await submit();
      expect(first, isNull, reason: 'لا رسالة نجاح بلا تأكيد');
      expect(container.read(cartProvider(station.id)), isNotEmpty,
          reason: 'السلة تبقى لإعادة المحاولة');

      final second = await submit();
      expect(second, isNotNull);
      expect(orders.ids, hasLength(1));
      expect(orders.ids.single, second!.id);
      final stored =
          await orders.watchForCustomer(second.customerId).first;
      expect(stored, hasLength(1));
      expect(stored.single.orderNumber, second.orderNumber);
    });

    test('وصل الطلب وضاع الرد ثم تغيّرت السلة: لا طلب مكرّر، وتُطرح أصنافه',
        () async {
      final cart = container.read(cartProvider(station.id).notifier);
      // 5 و6 فوق الحد الأدنى لمحطة النقاء (5 قطع) الذي يُفحص لحظة الإرسال.
      cart.setQuantity(demoProducts[0], 5);
      await submit(); // وصل للخادم، والرد ضاع
      cart.setQuantity(demoProducts[0], 6);
      // كان هذا ينشئ طلباً ثانياً (نفس الخمس قطع مرتين). الآن نكتشف أن
      // المحاولة السابقة وصلت، فنطرح ما أُرسل ونخبر العميل.
      final again = await submit();
      expect(again, isNull);
      expect(orders.ids, hasLength(1));
      expect('${container.read(placeOrderProvider).error}',
          contains('وصل للمحطة فعلاً'));
      expect(cart.quantityOf(demoProducts[0].id), 1,
          reason: 'القطعة المضافة بعد الإرسال تبقى');
    });

    test('سلة مختلفة بعد فشل لم يصل للخادم = محاولة جديدة بمعرّف جديد',
        () async {
      orders.reachServerOnFirstCall = false;
      final cart = container.read(cartProvider(station.id).notifier);
      cart.setQuantity(demoProducts[0], 5);
      expect(await submit(), isNull);
      expect(orders.ids, isEmpty);
      cart.setQuantity(demoProducts[0], 6);
      final order = await submit();
      expect(order, isNotNull);
      expect(orders.ids, hasLength(1));
      expect(order!.items.single.quantity, 6);
    });
  });
}
