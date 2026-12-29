// سلال مستقلة لكل محطة: الفصل، الطلب من محطة واحدة، التنظيف بعد النجاح،
// الحفظ على الجهاز لكل حساب، وعدم تكرار الطلب بعد إعادة فتح التطبيق.
//
// المثال المطلوب حرفياً: المحطة A (4 × 0.35 + 2 × 2.50 = 6.40)، والمحطة B
// (3 × 2.25 = 6.75)، والمحطة C (1 × 2.50). العميل يطلب من A وحدها.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/addresses/application/address_providers.dart';
import 'package:maak/src/features/addresses/domain/address.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/auth/data/auth_repository.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:maak/src/features/orders/application/order_providers.dart';
import 'package:maak/src/features/orders/data/order_repository.dart';
import 'package:maak/src/features/orders/domain/order.dart';
import 'package:maak/src/features/stations/application/cart_providers.dart';
import 'package:maak/src/features/stations/application/location_providers.dart';
import 'package:maak/src/features/stations/application/station_providers.dart';
import 'package:maak/src/features/stations/data/station_repository.dart';
import 'package:maak/src/features/stations/domain/product.dart';
import 'package:maak/src/features/stations/domain/station.dart';
import 'package:maak/src/features/stations/presentation/my_carts_screen.dart';
import 'package:maak/src/features/stations/presentation/station_detail_screen.dart';
import 'package:maak/src/features/stations/presentation/widgets/cart_icon_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _address = Address(
  id: 'a1',
  label: 'المنزل',
  city: 'العاصمة',
  district: 'قصبة عمان',
  region: 'زهران',
  street: 'شارع الملك فيصل',
  building: '32',
  floor: '3',
  apartment: '8',
  landmark: '',
  phone: '0791234567',
  latitude: 31.95,
  longitude: 35.9,
);

Station _station(
  String id,
  String name, {
  double fee = 0.5,
  int minimum = 0,
  bool open = true,
}) => Station(
  id: id,
  name: name,
  city: 'العاصمة',
  region: 'زهران',
  latitude: 31.95,
  longitude: 35.9,
  rating: 4.5,
  ratingCount: 10,
  deliveryFee: fee,
  minOrderGallons: minimum,
  etaMinFrom: 20,
  etaMinTo: 40,
  isOpen: open,
  isVerified: true,
);

Product _product(
  String id,
  String name,
  double price, {
  bool floor = false,
  double floorFee = 0,
}) => Product(
  id: id,
  name: name,
  description: '',
  price: price,
  category: ProductCategory.bottle,
  isAvailable: true,
  floorDeliveryAvailable: floor,
  floorDeliveryFee: floorFee,
);

// A: رسوم توصيل 0.50 وحد أدنى 6 قطع. B: توصيل مجاني وحد أدنى 3. C: رسوم 1.00.
final _a = _station('st-a', 'محطة النقاء', fee: 0.5, minimum: 6);
final _b = _station('st-b', 'محطة المنزل العذبة', fee: 0, minimum: 3);
final _c = _station('st-c', 'محطة الينابيع', fee: 1.0);
final _d = _station('st-d', 'محطة رابعة بلا سلة');

final _a1 = _product('bottle600', 'قارورة 600 مل', 0.35);
final _a2 = _product('carton', 'كرتونة مياه', 2.5, floor: true, floorFee: 0.25);
final _b1 = _product('gallon', 'جالون مياه', 2.25);
// نفس معرّف واسم وسعر منتج A، لكنه منتج المحطة C.
final _c1 = _product('carton', 'كرتونة مياه', 2.5);

/// يحتجز الإرسال حتى نسمح له، لنحاكي ما يفعله العميل أثناءه.
class _GatedOrders extends DevOrderRepository {
  Completer<void>? gate;
  final placed = <Order>[];

  @override
  Future<String> place(Order order) async {
    if (gate != null) await gate!.future;
    final id = await super.place(order);
    placed.add(order);
    return id;
  }
}

void main() {
  late SharedPreferences prefs;
  late DevAuthRepository auth;
  late DevStationRepository stations;
  late _GatedOrders orders;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    auth = DevAuthRepository();
    await auth.registerWithEmail(email: 'a@x.com', password: 'secret1');
    stations = DevStationRepository();
    for (final s in [_a, _b, _c, _d]) {
      await stations.saveStation(s);
    }
    await stations.saveProduct(_a.id, _a1);
    await stations.saveProduct(_a.id, _a2);
    await stations.saveProduct(_b.id, _b1);
    await stations.saveProduct(_c.id, _c1);
    orders = _GatedOrders();
  });

  List<Override> overrides() => [
    sharedPreferencesProvider.overrideWithValue(prefs),
    authRepositoryProvider.overrideWithValue(auth),
    stationRepositoryProvider.overrideWithValue(stations),
    orderRepositoryProvider.overrideWithValue(orders),
    selectedAddressProvider.overrideWithValue(_address),
    userLocationProvider.overrideWithValue((lat: 31.95, lng: 35.9)),
  ];

  Future<ProviderContainer> newContainer() async {
    final c = ProviderContainer(overrides: overrides());
    c.listen(authStateProvider, (_, _) {});
    c.listen(stationCartsProvider, (_, _) {});
    await c.read(authStateProvider.future);
    return c;
  }

  void fillExample(ProviderContainer c) {
    c.read(cartProvider(_a.id).notifier)
      ..setQuantity(_a1, 4)
      ..setQuantity(_a2, 2);
    c.read(cartProvider(_b.id).notifier).setQuantity(_b1, 3);
    c.read(cartProvider(_c.id).notifier).setQuantity(_c1, 1);
  }

  double subtotal(ProviderContainer c, String id) {
    final lines = c.read(cartProvider(id));
    return lines.fold(0.0, (s, l) => s + l.total);
  }

  group('A. فصل السلال', () {
    test('01-09، 40: كل محطة سلتها، ونفس المعرّف والاسم لا يختلط', () async {
      final c = await newContainer();
      addTearDown(c.dispose);
      fillExample(c);

      expect(subtotal(c, _a.id), closeTo(6.40, 1e-9));
      expect(subtotal(c, _b.id), closeTo(6.75, 1e-9));
      expect(subtotal(c, _c.id), closeTo(2.50, 1e-9));
      expect(c.read(cartCountProvider(_a.id)), 6);
      expect(c.read(cartCountProvider(_b.id)), 3);

      // زيادة «كرتونة مياه» في A لا تغيّر «كرتونة مياه» في C (نفس المعرّف).
      c.read(cartProvider(_a.id).notifier).setQuantity(_a2, 3);
      expect(c.read(cartProvider(_c.id).notifier).quantityOf('carton'), 1);
      c.read(cartProvider(_a.id).notifier).setQuantity(_a2, 2);

      // 10-11: محطة بلا سلة لا تعرض شيئاً من غيرها.
      expect(c.read(cartProvider(_d.id)), isEmpty);
      expect(c.read(cartCountProvider(_d.id)), 0);
    });

    test('12-16: سلتي تعرض ثلاث مجموعات؛ الحذف والإفراغ لمحطة وحدها', () async {
      final c = await newContainer();
      addTearDown(c.dispose);
      fillExample(c);

      var overview = c.read(cartsOverviewProvider);
      expect(overview.stationIds, [_a.id, _b.id, _c.id]);
      expect(overview.totalQuantity, 10);

      c.read(cartProvider(_a.id).notifier).setQuantity(_a1, 0); // 14
      c.read(cartProvider(_b.id).notifier).clear(); // 15
      overview = c.read(cartsOverviewProvider);
      expect(overview.stationIds, [_a.id, _c.id]);
      expect(subtotal(c, _a.id), closeTo(5.0, 1e-9));
      expect(subtotal(c, _c.id), closeTo(2.5, 1e-9)); // 16
      expect(overview.totalQuantity, 3);
    });
  });

  group('B. طلب محطة واحدة', () {
    test('17-27: طلب A وحدها: أصنافها ورسومها فقط، وB وC كما هما', () async {
      final c = await newContainer();
      addTearDown(c.dispose);
      fillExample(c);

      final order = await c
          .read(placeOrderProvider.notifier)
          .submit(station: _a, address: _address, expectedDeliveryFee: 0.5);

      expect(order, isNotNull, reason: '${c.read(placeOrderProvider).error}');
      expect(order!.stationId, _a.id);
      expect(order.items.map((i) => i.productId).toSet(), {
        'bottle600',
        'carton',
      });
      expect(order.subtotal, closeTo(6.40, 1e-9));
      expect(order.deliveryFee, 0.5);
      expect(order.total, closeTo(6.90, 1e-9));
      expect(order.paymentMethod, PaymentMethod.cash);
      expect(order.status, OrderStatus.pending);

      // طلب واحد، للمحطة A وحدها.
      expect(orders.placed, hasLength(1));
      final forB = await orders.watchForStation(_b.id).first;
      final forC = await orders.watchForStation(_c.id).first;
      expect(forB, isEmpty);
      expect(forC, isEmpty);

      expect(c.read(cartProvider(_a.id)), isEmpty);
      expect(subtotal(c, _b.id), closeTo(6.75, 1e-9));
      expect(subtotal(c, _c.id), closeTo(2.50, 1e-9));
      expect(c.read(cartsOverviewProvider).totalQuantity, 4);
    });

    test(
      '28-30: B لاحقاً طلب ثانٍ مستقل بمعرّفه ورسومه (توصيل مجاني)',
      () async {
        final c = await newContainer();
        addTearDown(c.dispose);
        fillExample(c);
        final first = await c
            .read(placeOrderProvider.notifier)
            .submit(station: _a, address: _address, expectedDeliveryFee: 0.5);
        final second = await c
            .read(placeOrderProvider.notifier)
            .submit(station: _b, address: _address, expectedDeliveryFee: 0);

        expect(
          second,
          isNotNull,
          reason: '${c.read(placeOrderProvider).error}',
        );
        expect(second!.id, isNot(first!.id));
        expect(second.orderNumber, isNot(first.orderNumber));
        expect(second.stationId, _b.id);
        expect(second.deliveryFee, 0, reason: 'مجاني B لا يخص A');
        expect(second.total, closeTo(6.75, 1e-9));
        expect(first.deliveryFee, 0.5, reason: 'مجاني B لا يجعل A مجانية');
        expect(subtotal(c, _c.id), closeTo(2.50, 1e-9));
      },
    );

    test('20، 44: سلة B الكبيرة لا تستوفي الحد الأدنى لـ A', () async {
      final c = await newContainer();
      addTearDown(c.dispose);
      c.read(cartProvider(_a.id).notifier).setQuantity(_a1, 2); // أقل من 6
      c.read(cartProvider(_b.id).notifier).setQuantity(_b1, 50);

      final order = await c
          .read(placeOrderProvider.notifier)
          .submit(station: _a, address: _address, expectedDeliveryFee: 0.5);
      expect(order, isNull);
      expect('${c.read(placeOrderProvider).error}', contains('الحد الأدنى'));
      expect(c.read(cartCountProvider(_a.id)), 2, reason: 'السلة لا تُفرَّغ');
      expect(c.read(cartCountProvider(_b.id)), 50);
      expect(orders.placed, isEmpty);
    });

    test('45: رسوم الطابق من منتجات المحطة المختارة فقط', () async {
      final c = await newContainer();
      addTearDown(c.dispose);
      fillExample(c);
      // C فيها «كرتونة» بنفس المعرّف بلا توصيل طابق: لا تؤثر على A.
      final order = await c
          .read(placeOrderProvider.notifier)
          .submit(
            station: _a,
            address: _address,
            floorNumber: '3',
            expectedDeliveryFee: 0.5,
          );
      expect(order, isNotNull, reason: '${c.read(placeOrderProvider).error}');
      expect(order!.floorFee, 0.25);
      expect(order.total, closeTo(6.40 + 0.5 + 0.25, 1e-9));

      // C لا تدعم الطابق: يُرفض الخيار ولا تأخذ رسوم A.
      final fromC = await c
          .read(placeOrderProvider.notifier)
          .submit(
            station: _c,
            address: _address,
            floorNumber: '3',
            expectedDeliveryFee: 1.0,
          );
      expect(fromC, isNull);
      expect(c.read(cartCountProvider(_c.id)), 1);
    });
  });

  group('C. تغييرات المحطة', () {
    test('31، 39: تغيير سعر في A لا يمس B وC', () async {
      final c = await newContainer();
      addTearDown(c.dispose);
      fillExample(c);
      for (final id in [_a.id, _b.id, _c.id]) {
        c.listen(liveCartProvider(id), (_, _) {});
      }
      await stations.saveProduct(_a.id, _a1.copyWith(price: 0.40));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      final a = c.read(liveCartProvider(_a.id));
      expect(a.hasChanges, isTrue);
      expect(a.subtotal, closeTo(4 * 0.40 + 5.0, 1e-9));
      expect(c.read(liveCartProvider(_b.id)).hasChanges, isFalse);
      expect(c.read(liveCartProvider(_c.id)).hasChanges, isFalse);
      expect(c.read(liveCartProvider(_c.id)).subtotal, closeTo(2.5, 1e-9));
    });

    test('35: إغلاق C يمنع طلبها ويبقي سلتها', () async {
      final c = await newContainer();
      addTearDown(c.dispose);
      fillExample(c);
      await stations.saveStation(_c.copyWith(isOpen: false));
      final order = await c
          .read(placeOrderProvider.notifier)
          .submit(station: _c, address: _address, expectedDeliveryFee: 1.0);
      expect(order, isNull);
      expect(c.read(cartCountProvider(_c.id)), 1);
      expect(c.read(cartCountProvider(_a.id)), 6);
    });
  });

  group('E. الفشل والتزامن', () {
    test(
      '49-51: فشل الاتصال لا يفرّغ أي سلة، وإعادة المحاولة تنجح مرة واحدة',
      () async {
        final c = await newContainer();
        addTearDown(c.dispose);
        fillExample(c);
        stations.setOffline(true);
        expect(
          await c
              .read(placeOrderProvider.notifier)
              .submit(station: _a, address: _address, expectedDeliveryFee: 0.5),
          isNull,
        );
        expect(c.read(cartsOverviewProvider).totalQuantity, 10);
        stations.setOffline(false);
        expect(
          await c
              .read(placeOrderProvider.notifier)
              .submit(station: _a, address: _address, expectedDeliveryFee: 0.5),
          isNotNull,
        );
        expect(orders.placed, hasLength(1));
      },
    );

    test('56-57، 60: ما يُضاف أثناء الإرسال يبقى في السلة', () async {
      final c = await newContainer();
      addTearDown(c.dispose);
      fillExample(c);
      orders.gate = Completer<void>();
      final pending = c
          .read(placeOrderProvider.notifier)
          .submit(station: _a, address: _address, expectedDeliveryFee: 0.5);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      // العميل يزيد القوارير من 4 إلى 7 والطلب قيد الإرسال.
      c.read(cartProvider(_a.id).notifier).setQuantity(_a1, 7);
      orders.gate!.complete();
      final order = await pending;

      expect(order, isNotNull, reason: '${c.read(placeOrderProvider).error}');
      expect(
        order!.items.firstWhere((i) => i.productId == 'bottle600').quantity,
        4,
      );
      // أُرسلت 4 وأُضيفت 3: تبقى 3، والكرتونة (أُرسلت كلها) تخرج.
      final left = c.read(cartProvider(_a.id));
      expect(left, hasLength(1));
      expect(left.single.product.id, 'bottle600');
      expect(left.single.quantity, 3);
      expect(c.read(cartCountProvider(_b.id)), 3);
    });

    test(
      '53، 58-59: وصل الطلب وأُغلق التطبيق قبل الرد: لا تكرار بعد الفتح',
      () async {
        // الجلسة الأولى: الطلب يصل والرد لا يصل، ثم يُغلق التطبيق.
        final lost = _LostOnce();
        orders = lost;
        final c1 = await newContainer();
        fillExample(c1);
        expect(
          await c1
              .read(placeOrderProvider.notifier)
              .submit(station: _a, address: _address, expectedDeliveryFee: 0.5),
          isNull,
        );
        c1.dispose();

        // فتح التطبيق من جديد: السلال محفوظة، والعميل يزيد صنفاً ثم يؤكّد.
        final c2 = await newContainer();
        addTearDown(c2.dispose);
        expect(c2.read(cartCountProvider(_a.id)), 6);
        c2.read(cartProvider(_a.id).notifier).setQuantity(_a1, 5);
        final retry = await c2
            .read(placeOrderProvider.notifier)
            .submit(station: _a, address: _address, expectedDeliveryFee: 0.5);

        expect(retry, isNull);
        expect('${c2.read(placeOrderProvider).error}', contains('وصل للمحطة'));
        expect(lost.ids, hasLength(1), reason: 'لا طلب ثانٍ');
        // ما أُرسل (4 قوارير + 2 كرتونة) خرج، والقارورة الإضافية بقيت.
        expect(c2.read(cartProvider(_a.id)).single.quantity, 1);
        expect(c2.read(cartCountProvider(_b.id)), 3);
      },
    );
  });

  group('F. الحفظ وعزل الحسابات', () {
    test('61-63، 71-72: السلال تبقى بعد إعادة الفتح، ولا يراها حساب آخر',
        () async {
      // حساب الدخول من تيار نتحكم به: العميل A ثم خروج ثم العميل B.
      final uid = StreamController<String?>.broadcast();
      String? current = 'customer-a';
      ProviderContainer open() {
        final c = ProviderContainer(overrides: [
          ...overrides(),
          authStateProvider.overrideWith((ref) async* {
            yield current;
            yield* uid.stream;
          }),
        ]);
        c.listen(stationCartsProvider, (_, _) {});
        return c;
      }

      Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 5));
      void switchTo(String? id) {
        current = id;
        uid.add(id);
      }

      final c1 = open();
      await settle();
      fillExample(c1);
      c1.dispose();

      // إعادة فتح التطبيق: سلال A كما هي.
      final c2 = open();
      addTearDown(c2.dispose);
      await settle();
      expect(c2.read(cartsOverviewProvider).stationIds, [_a.id, _b.id, _c.id]);
      expect(subtotal(c2, _a.id), closeTo(6.40, 1e-9));

      switchTo(null); // خروج
      await settle();
      expect(c2.read(cartsOverviewProvider).isEmpty, isTrue);

      switchTo('customer-b'); // حساب آخر على نفس الجهاز
      await settle();
      expect(c2.read(cartsOverviewProvider).isEmpty, isTrue);
      c2.read(cartProvider(_b.id).notifier).setQuantity(_b1, 1);

      switchTo('customer-a'); // صاحب السلال يعود
      await settle();
      expect(c2.read(cartCountProvider(_b.id)), 3);
      expect(c2.read(cartsOverviewProvider).totalQuantity, 10);

      switchTo('customer-b');
      await settle();
      expect(c2.read(cartsOverviewProvider).totalQuantity, 1);
      expect(prefs.getString(cartsStorageKey('customer-b')), isNot(contains('bottle600')));
      await uid.close();
    });

    test('سجلات محفوظة مبهمة لا تُنسب لمحطة بالتخمين', () {
      final skipped = <String>[];
      final carts = decodeCarts(
        '{"v":1,"carts":{'
        '"st-a":[{"stationId":"st-a","productId":"p1","quantity":2,"product":{"name":"x","price":1}},'
        '{"stationId":"st-b","productId":"p2","quantity":1,"product":{"name":"y","price":1}},'
        '{"productId":"p3","quantity":1,"product":{"name":"z","price":1}},'
        '{"stationId":"st-a","productId":"p4","quantity":"3","product":{}}]}}',
        skipped: skipped,
      );
      expect(carts.keys, ['st-a']);
      expect(carts['st-a']!.map((l) => l.product.id), ['p1']);
      expect(skipped, hasLength(3));
      expect(decodeCarts('not json', skipped: skipped), isEmpty);
    });

    test('ترميز ثم فك: نفس السلال والكميات واللقطة', () {
      final carts = {
        _a.id: [CartLine(product: _a2, quantity: 2)],
        _c.id: [CartLine(product: _c1, quantity: 1)],
      };
      final back = decodeCarts(encodeCarts(carts));
      expect(back[_a.id]!.single.product.floorDeliveryFee, 0.25);
      expect(back[_c.id]!.single.product.floorDeliveryAvailable, isFalse);
      expect(back[_a.id]!.single.quantity, 2);
    });
  });

  group('الواجهة', () {
    Future<ProviderContainer> pump(WidgetTester tester, Widget home) async {
      final c = ProviderContainer(overrides: overrides());
      addTearDown(c.dispose);
      c.listen(authStateProvider, (_, _) {});
      await tester.runAsync(() => c.read(authStateProvider.future));
      fillExample(c);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            home: Directionality(textDirection: TextDirection.rtl, child: home),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      return c;
    }

    testWidgets('سلتي: مجموعة لكل محطة بمجموعها، بلا مجموع موحّد للدفع', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(420, 2000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await pump(tester, const MyCartsScreen());

      expect(find.text('سلتي'), findsOneWidget);
      expect(find.text(_a.name), findsOneWidget);
      expect(find.text(_b.name), findsOneWidget);
      expect(find.text(_c.name), findsOneWidget);
      expect(find.text('6.40 د.أ'), findsWidgets);
      expect(find.text('6.75 د.أ'), findsWidgets);
      expect(find.text('2.50 د.أ'), findsWidgets);
      expect(find.text('إتمام طلب المحطة'), findsNWidgets(3));
      expect(
        find.text('15.65 د.أ'),
        findsNothing,
        reason: 'لا مجموع موحّد للمحطات الثلاث',
      );
      expect(find.text('4 × قارورة 600 مل'), findsOneWidget);
    });

    testWidgets('شريط المحطة يعرض سلة المحطة وحدها', (tester) async {
      final c = await pump(tester, StationDetailScreen(initialStation: _b));
      expect(find.text('سلة ${_b.name}'), findsOneWidget);
      expect(find.text('3 منتجات · 6.75 د.أ'), findsOneWidget);
      expect(find.textContaining('6.40'), findsNothing);
      c.read(cartProvider(_b.id).notifier).clear();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('سلة ${_b.name}'), findsNothing);
    });

    testWidgets('محطة بلا سلة: لا شريط لسلة محطة أخرى', (tester) async {
      await pump(tester, StationDetailScreen(initialStation: _d));
      expect(find.textContaining('سلة '), findsNothing);
      expect(find.text('عرض السلة'), findsNothing);
    });

    testWidgets('شارة سلتي = مجموع القطع في كل المحطات', (tester) async {
      final c = await pump(
        tester,
        const Scaffold(body: Center(child: CartIconButton())),
      );
      expect(find.text('10'), findsOneWidget);
      c.read(cartProvider(_c.id).notifier).clear();
      await tester.pump();
      expect(find.text('9'), findsOneWidget);
    });
  });
}

/// الطلب الأول يصل للخادم ويضيع ردّه.
class _LostOnce extends _GatedOrders {
  int calls = 0;
  final ids = <String>{};

  @override
  Future<String> place(Order order) async {
    calls++;
    final id = await super.place(order);
    ids.add(id);
    if (calls == 1) throw Exception('انقطع الاتصال');
    return id;
  }
}
