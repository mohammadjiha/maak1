// مزامنة تعديلات صاحب المحطة مع شاشات العميل المفتوحة.
//
// «صاحب المحطة» هنا يكتب في المستودع نفسه الذي يقرأ منه العميل (نسخة
// التطوير في الذاكرة تبثّ كل تعديل لمستمعيها كما يفعل Firestore)، والعميل
// على صفحة المحطة أو المنتج أو السلة طوال الوقت، بلا تنقّل ولا تحديث يدوي.
// المزامنة الفعلية عبر Firebase بين جلستين مختبرة على المحاكي في
// tool/rules_test/station_sync_test.mjs.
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
import 'package:maak/src/features/orders/domain/order.dart';
import 'package:maak/src/features/stations/application/cart_providers.dart';
import 'package:maak/src/features/stations/application/location_providers.dart';
import 'package:maak/src/features/stations/application/station_providers.dart';
import 'package:maak/src/features/stations/data/station_repository.dart';
import 'package:maak/src/features/stations/domain/product.dart';
import 'package:maak/src/features/stations/domain/station.dart';
import 'package:maak/src/features/stations/presentation/cart_screen.dart';
import 'package:maak/src/features/stations/presentation/product_details_screen.dart';
import 'package:maak/src/features/stations/presentation/station_detail_screen.dart';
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

final Station _naqaa = demoStations.firstWhere((s) => s.id == 'naqaa');
final Product _gallon = demoProducts[0]; // 1.50
final Product _carton = demoProducts[1]; // 2.50

/// يلتقط ما ترسله شاشة السلة بلا إنشاء طلب.
class _CapturePlaceOrder extends PlaceOrderController {
  String? note;

  @override
  Future<Order?> submit({
    required Station station,
    required Address address,
    String? floorNumber,
    double discount = 0.0,
    String note = '',
    PaymentMethod paymentMethod = PaymentMethod.cash,
    double? expectedDeliveryFee,
  }) async {
    this.note = note;
    return null;
  }
}

void main() {
  late DevStationRepository repo;
  late SharedPreferences prefs;
  late DevAuthRepository auth;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    auth = DevAuthRepository();
    await auth.registerWithEmail(email: 'c@x.com', password: 'secret1');
    repo = DevStationRepository();
  });

  List<Override> overrides() => [
    sharedPreferencesProvider.overrideWithValue(prefs),
    authRepositoryProvider.overrideWithValue(auth),
    stationRepositoryProvider.overrideWithValue(repo),
    selectedAddressProvider.overrideWithValue(_address),
    userLocationProvider.overrideWithValue((lat: 31.95, lng: 35.9)),
  ];

  /// حالة الدخول تصل من تيار؛ السلة تُبنى من جديد عند وصولها، فننتظرها
  /// قبل تعبئة السلة كما يحدث في التطبيق (العميل داخل قبل أن يتسوّق).
  Future<void> ready(ProviderContainer c) async {
    c.listen(authStateProvider, (_, _) {});
    await c.read(authStateProvider.future);
  }

  Future<Station> current() async => (await repo.fetchStation('naqaa'))!;

  // ─────────────── السلة الحيّة (بلا واجهة) ───────────────
  group('السلة تتبع منتجات المحطة الحالية', () {
    late ProviderContainer c;
    setUp(() => ready(c = ProviderContainer(overrides: overrides())));
    tearDown(() => c.dispose());

    Future<LiveCart> settle() async {
      final sub = c.listen(liveCartProvider('naqaa'), (_, _) {});
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      final v = c.read(liveCartProvider('naqaa'));
      sub.close();
      return v;
    }

    test(
      '28) تغيّر السعر بعد الإضافة: المجموع بالسعر الجديد ويُطلب تأكيد',
      () async {
        final sub = c.listen(liveCartProvider('naqaa'), (_, _) {});
        c.read(cartProvider('naqaa').notifier).setQuantity(_gallon, 5);
        await repo.saveProduct('naqaa', _gallon.copyWith(price: 2.0));
        await Future<void>.delayed(Duration.zero);
        final cart = c.read(liveCartProvider('naqaa'));
        expect(cart.lines.single.change, CartLineChange.price);
        expect(cart.subtotal, closeTo(10.0, 0.001));
        expect(cart.hasChanges, isTrue);
        expect(c.read(cartTotalProvider('naqaa')), closeTo(10.0, 0.001));

        // الموافقة تعتمد السعر الجديد فيختفي التنبيه.
        c
            .read(cartProvider('naqaa').notifier)
            .acceptLatest(
              cart.lines.where((l) => l.orderable).map((l) => l.current),
            );
        await Future<void>.delayed(Duration.zero);
        expect(c.read(liveCartProvider('naqaa')).hasChanges, isFalse);
        expect(c.read(cartProvider('naqaa')).single.product.price, 2.0);
        sub.close();
      },
    );

    test('25) صار غير متوفر: لا يدخل المجموع ولا العدد', () async {
      c.read(cartProvider('naqaa').notifier)
        ..setQuantity(_gallon, 5)
        ..setQuantity(_carton, 1);
      await repo.saveProduct('naqaa', _carton.copyWith(isAvailable: false));
      final cart = await settle();
      final carton = cart.lines.firstWhere(
        (l) => l.line.product.id == 'carton330',
      );
      expect(carton.change, CartLineChange.unavailable);
      expect(cart.subtotal, closeTo(7.5, 0.001));
      expect(cart.count, 5);
    });

    test('26) حُذف المنتج أو أُخفي: يظهر كمحذوف ويخرج بعد الموافقة', () async {
      c.read(cartProvider('naqaa').notifier)
        ..setQuantity(_gallon, 5)
        ..setQuantity(_carton, 1);
      await repo.deleteProduct('naqaa', 'carton330');
      await repo.saveProduct('naqaa', _gallon.copyWith(published: false));
      final cart = await settle();
      expect(
        cart.lines.map((l) => l.change),
        everyElement(CartLineChange.removed),
      );
      expect(cart.subtotal, 0);
      c
          .read(cartProvider('naqaa').notifier)
          .acceptLatest(
            cart.lines.where((l) => l.orderable).map((l) => l.current),
          );
      expect(c.read(cartProvider('naqaa')), isEmpty);
    });

    test('16) تغيّرت رسوم الطابق: تنبيه بلا تغيير سعر', () async {
      c.read(cartProvider('naqaa').notifier).setQuantity(_gallon, 5);
      await repo.saveProduct(
        'naqaa',
        _gallon.copyWith(floorDeliveryAvailable: true, floorDeliveryFee: 0.5),
      );
      final cart = await settle();
      expect(cart.lines.single.change, CartLineChange.floor);
      expect(cart.subtotal, closeTo(7.5, 0.001));
    });
  });

  // ─────────────── بطاقات الرئيسية والبحث والمفضلة ───────────────
  test('بطاقات الرئيسية والبحث تتبع تعديلات المحطة وإيقافها', () async {
    final c = ProviderContainer(overrides: overrides());
    addTearDown(c.dispose);
    await ready(c);
    c.listen(visibleStationsProvider, (_, _) {});
    await Future<void>.delayed(Duration.zero);
    expect(c.read(visibleStationsProvider).map((s) => s.id), contains('naqaa'));

    await repo.saveStation(
        (await current()).copyWith(name: 'ينبوع الشمال', deliveryFee: 0.9));
    await Future<void>.delayed(Duration.zero);
    final card =
        c.read(visibleStationsProvider).firstWhere((s) => s.id == 'naqaa');
    expect(card.name, 'ينبوع الشمال');
    expect(card.deliveryFee, 0.9);
    c.read(stationQueryProvider.notifier).set('ينبوع');
    expect(c.read(visibleStationsProvider).map((s) => s.id), ['naqaa']);

    // أوقفها المشرف: تختفي من القائمة والبحث (والمفضلة تقرأ نفس المصدر).
    c.read(stationQueryProvider.notifier).set('');
    await repo.saveStation((await current()).copyWith(blocked: true));
    await Future<void>.delayed(Duration.zero);
    expect(c.read(visibleStationsProvider).map((s) => s.id),
        isNot(contains('naqaa')));
  });

  // ─────────────── التحقق لحظة الإرسال من الخادم ───────────────
  group('الإرسال يتحقق من بيانات المحطة الحالية', () {
    late ProviderContainer c;
    setUp(() => ready(c = ProviderContainer(overrides: overrides())));
    tearDown(() => c.dispose());

    Future<String?> submitError({double? fee}) async {
      final order = await c
          .read(placeOrderProvider.notifier)
          .submit(station: _naqaa, address: _address, expectedDeliveryFee: fee);
      return order == null ? '${c.read(placeOrderProvider).error}' : null;
    }

    test('09) رسوم التوصيل تغيّرت عمّا رآه العميل: لا طلب', () async {
      c.read(cartProvider('naqaa').notifier).setQuantity(_gallon, 5);
      await repo.saveStation((await current()).copyWith(deliveryFee: 1.25));
      final err = await submitError(fee: 0);
      expect(err, contains('رسوم التوصيل'));
      expect(c.read(cartProvider('naqaa')), isNotEmpty);
      // بعد موافقته على الرسوم الجديدة يُرسل بها.
      expect(await submitError(fee: 1.25), isNull);
    });

    test('29) رُفع الحد الأدنى والسلة مفتوحة: لا طلب', () async {
      c.read(cartProvider('naqaa').notifier).setQuantity(_gallon, 5);
      await repo.saveStation((await current()).copyWith(minOrderGallons: 8));
      expect(await submitError(fee: 0), contains('الحد الأدنى'));
    });

    test('30) أُغلقت المحطة والسلة مفتوحة: لا طلب', () async {
      c.read(cartProvider('naqaa').notifier).setQuantity(_gallon, 5);
      await repo.saveStation((await current()).copyWith(isOpen: false));
      expect(await submitError(fee: 0), contains('مغلقة'));
    });

    test('أوقفها المشرف والسلة مفتوحة: لا طلب', () async {
      c.read(cartProvider('naqaa').notifier).setQuantity(_gallon, 5);
      await repo.saveStation((await current()).copyWith(blocked: true));
      expect(await submitError(fee: 0), contains('لم تعد تستقبل'));
    });

    test('33) بلا اتصال: لا طلب بأسعار الكاش', () async {
      c.read(cartProvider('naqaa').notifier).setQuantity(_gallon, 5);
      repo.setOffline(true);
      expect(await submitError(fee: 0), contains('لا يوجد اتصال'));
      repo.setOffline(false);
      expect(await submitError(fee: 0), isNull);
    });
  });

  // ─────────────── الشاشات المفتوحة ───────────────
  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    ProviderContainer? container,
  }) async {
    tester.view.physicalSize = const Size(1000, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container!,
        child: MaterialApp(
          home: Directionality(textDirection: TextDirection.rtl, child: screen),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('صفحة المحطة مفتوحة: كل تعديل يظهر بلا تنقّل', (tester) async {
    final c = ProviderContainer(overrides: overrides());
    addTearDown(c.dispose);
    await tester.runAsync(() => ready(c));
    await pump(
      tester,
      StationDetailScreen(initialStation: _naqaa),
      container: c,
    );
    expect(find.text('1.50 د.أ', findRichText: true), findsOneWidget);
    expect(find.text('2 منتج'), findsOneWidget);

    // 21) السعر.
    await tester.runAsync(
      () => repo.saveProduct('naqaa', _gallon.copyWith(price: 1.75)),
    );
    await settle(tester);
    expect(find.text('1.75 د.أ', findRichText: true), findsOneWidget);
    expect(find.text('1.50 د.أ', findRichText: true), findsNothing);

    // 19، 20، 24) الاسم والوصف والحجم.
    await tester.runAsync(
      () => repo.saveProduct(
        'naqaa',
        _gallon.copyWith(
          price: 1.75,
          name: 'جالون معدّل',
          description: 'وصف جديد',
          packageSize: 18,
        ),
      ),
    );
    await settle(tester);
    expect(find.text('جالون معدّل'), findsOneWidget);
    expect(find.text('وصف جديد'), findsOneWidget);
    expect(find.text('18 لتر'), findsOneWidget);

    // 18) منتج جديد + العدد + التصنيفات.
    await tester.runAsync(
      () => repo.saveProduct(
        'naqaa',
        const Product(
          id: 'bottle1',
          name: 'قارورة جديدة',
          description: '',
          price: 0.4,
          category: ProductCategory.bottle,
          isAvailable: true,
        ),
      ),
    );
    await settle(tester);
    expect(find.text('قارورة جديدة'), findsOneWidget);
    expect(find.text('3 منتج'), findsOneWidget);
    expect(find.text('قوارير'), findsOneWidget);

    // 26) حذف.
    await tester.runAsync(() => repo.deleteProduct('naqaa', 'bottle1'));
    await settle(tester);
    expect(find.text('قارورة جديدة'), findsNothing);
    expect(find.text('2 منتج'), findsOneWidget);

    // 25) غير متوفر.
    await tester.runAsync(
      () => repo.saveProduct('naqaa', _carton.copyWith(isAvailable: false)),
    );
    await settle(tester);
    expect(find.text('غير متوفر'), findsOneWidget);

    // 01، 12) اسم المحطة والحد الأدنى.
    await tester.runAsync(
      () async => repo.saveStation(
        (await current()).copyWith(name: 'النقاء الجديدة', minOrderGallons: 9),
      ),
    );
    await settle(tester);
    expect(find.textContaining('النقاء الجديدة'), findsWidgets);
    expect(find.text('9'), findsOneWidget);

    // 07) إغلاق مؤقت.
    await tester.runAsync(
      () async => repo.saveStation((await current()).copyWith(isOpen: false)),
    );
    await settle(tester);
    expect(find.textContaining('المحطة مغلقة الآن'), findsOneWidget);

    // 08) إعادة فتح.
    await tester.runAsync(
      () async => repo.saveStation((await current()).copyWith(isOpen: true)),
    );
    await settle(tester);
    expect(find.textContaining('المحطة مغلقة الآن'), findsNothing);

    // 33) انقطاع ثم عودة.
    repo.setOffline(true);
    await settle(tester);
    expect(find.textContaining('أنت غير متصل'), findsOneWidget);
    repo.setOffline(false);
    await settle(tester);
    expect(find.textContaining('أنت غير متصل'), findsNothing);

    // أوقفها المشرف: لا تبقى معروضة كأنها تستقبل طلبات.
    await tester.runAsync(
      () async => repo.saveStation((await current()).copyWith(blocked: true)),
    );
    await settle(tester);
    expect(find.text('هذه المحطة لم تعد متاحة للطلب حالياً.'), findsOneWidget);
  });

  testWidgets(
    'صفحة المنتج مفتوحة: الوصف والسعر يتحدّثان، والحذف يوقف الإضافة',
    (tester) async {
      final c = ProviderContainer(overrides: overrides());
      addTearDown(c.dispose);
      await pump(
        tester,
        ProductDetailsScreen(
          product: _gallon,
          stationId: 'naqaa',
          stationName: _naqaa.name,
        ),
        container: c,
      );
      expect(find.text('1.50 د.أ'), findsOneWidget);

      await tester.runAsync(
        () => repo.saveProduct(
          'naqaa',
          _gallon.copyWith(price: 2.25, description: 'وصف محدّث للمنتج'),
        ),
      );
      await settle(tester);
      expect(find.text('2.25 د.أ'), findsOneWidget);
      expect(find.text('وصف محدّث للمنتج'), findsOneWidget);

      await tester.runAsync(() => repo.deleteProduct('naqaa', 'gallon5'));
      await settle(tester);
      expect(find.text('لم يعد متوفراً'), findsOneWidget);
      final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      expect(button.onPressed, isNull);
    },
  );

  testWidgets('السلة مفتوحة: السعر والرسوم الجديدة تظهر ويُطلب تأكيدها', (
    tester,
  ) async {
    final c = ProviderContainer(overrides: overrides());
    addTearDown(c.dispose);
    await tester.runAsync(() => ready(c));
    c.read(cartProvider('naqaa').notifier).setQuantity(_gallon, 5);
    await pump(tester, CartScreen(station: _naqaa), container: c);
    expect(find.text('7.50 د.أ'), findsWidgets);
    expect(find.text('موافق على القيم الجديدة'), findsNothing);

    // 28) السعر تغيّر والسلة مفتوحة.
    await tester.runAsync(
      () => repo.saveProduct('naqaa', _gallon.copyWith(price: 2.0)),
    );
    await settle(tester);
    expect(find.textContaining('تغيّر السعر من 1.50 إلى 2.00'), findsOneWidget);
    expect(find.text('10.00 د.أ'), findsWidgets);
    expect(find.textContaining('راجعها ووافق عليها'), findsOneWidget);

    await tester.tap(find.text('موافق على القيم الجديدة'));
    await settle(tester);
    expect(find.text('موافق على القيم الجديدة'), findsNothing);

    // 09، 10) رسوم التوصيل تغيّرت والسلة مفتوحة.
    await tester.runAsync(
      () async =>
          repo.saveStation((await current()).copyWith(deliveryFee: 1.0)),
    );
    await settle(tester);
    expect(
      find.textContaining('رسوم التوصيل صارت 1.00 د.أ بدل مجاني'),
      findsOneWidget,
    );
    expect(find.text('11.00 د.أ'), findsWidgets);
    await tester.tap(find.text('موافق على القيم الجديدة'));
    await settle(tester);
    expect(find.text('موافق على القيم الجديدة'), findsNothing);

    // 29) الحد الأدنى ارتفع والسلة مفتوحة.
    await tester.runAsync(
      () async =>
          repo.saveStation((await current()).copyWith(minOrderGallons: 7)),
    );
    await settle(tester);
    expect(find.textContaining('الحد الأدنى للطلب من'), findsWidgets);

    // 30) أُغلقت والسلة مفتوحة.
    await tester.runAsync(
      () async => repo.saveStation((await current()).copyWith(isOpen: false)),
    );
    await settle(tester);
    expect(find.text('المحطة مغلقة حالياً، لا يمكن الطلب'), findsOneWidget);
  });

  testWidgets('ملاحظة للسائق كُتبت قبل التأكيد مباشرة تُرسل مع الطلب', (
    tester,
  ) async {
    final capture = _CapturePlaceOrder();
    final c = ProviderContainer(
      overrides: [
        ...overrides(),
        placeOrderProvider.overrideWith(() => capture),
      ],
    );
    addTearDown(c.dispose);
    await tester.runAsync(() => ready(c));
    // مفتوحة دائماً: وقت تشغيل الاختبار لا يغيّر النتيجة.
    await tester.runAsync(
      () async =>
          repo.saveStation((await current()).copyWith(opensAt: '', closesAt: '')),
    );
    c.read(cartProvider('naqaa').notifier).setQuantity(_gallon, 5);
    await pump(tester, CartScreen(station: _naqaa), container: c);
    await settle(tester);

    final note = find.widgetWithText(TextField, 'ملاحظة للسائق (اختياري)');
    await tester.scrollUntilVisible(
      note,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(note, 'اتصل قبل الوصول');
    await tester.tap(find.textContaining('تأكيد طلب المحطة'));
    await settle(tester);
    expect(capture.note, 'اتصل قبل الوصول');
    await tester.pump(const Duration(seconds: 10));
  });
}
