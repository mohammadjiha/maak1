// واجهات الحفظ والاستعادة: «تذكرني» في شاشة الدخول، واستعادة مسودة إتمام
// الطلب في سلة المحطة دون إرسال أي شيء.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/core/persistence/local_store.dart';
import 'package:maak/src/features/addresses/application/address_providers.dart';
import 'package:maak/src/features/addresses/domain/address.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/auth/application/remember_me.dart';
import 'package:maak/src/features/auth/data/auth_repository.dart';
import 'package:maak/src/features/auth/presentation/email_login_screen.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:maak/src/features/orders/application/order_providers.dart';
import 'package:maak/src/features/orders/data/order_repository.dart';
import 'package:maak/src/features/orders/domain/order.dart';
import 'package:maak/src/features/stations/application/cart_providers.dart';
import 'package:maak/src/features/stations/application/checkout_draft.dart';
import 'package:maak/src/features/stations/application/station_providers.dart';
import 'package:maak/src/features/stations/data/station_repository.dart';
import 'package:maak/src/features/stations/domain/product.dart';
import 'package:maak/src/features/stations/domain/station.dart';
import 'package:maak/src/features/stations/presentation/cart_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _station = Station(
  id: 'st-a',
  name: 'محطة النقاء',
  city: 'العاصمة',
  region: 'زهران',
  latitude: 31.95,
  longitude: 35.9,
  rating: 4.5,
  ratingCount: 10,
  deliveryFee: 0.5,
  minOrderGallons: 0,
  etaMinFrom: 20,
  etaMinTo: 40,
  isOpen: true,
  isVerified: true,
);

const _product = Product(
  id: 'p1',
  name: 'جالون',
  description: '',
  price: 2.5,
  category: ProductCategory.gallon,
  isAvailable: true,
);

const _address = Address(
  id: 'a1',
  label: 'المنزل',
  city: 'العاصمة',
  district: 'قصبة عمان',
  region: 'زهران',
  street: 'شارع',
  building: '1',
  floor: '1',
  apartment: '1',
  landmark: '',
  phone: '0791234567',
  latitude: 31.95,
  longitude: 35.9,
);

class _CountingOrders extends DevOrderRepository {
  int placed = 0;

  @override
  Future<String> place(Order order) {
    placed++;
    return super.place(order);
  }
}

void main() {
  late SharedPreferences prefs;
  late DevAuthRepository auth;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    auth = DevAuthRepository();
  });

  Widget app(ProviderContainer c, Widget home) => UncontrolledProviderScope(
    container: c,
    child: MaterialApp(
      home: Directionality(textDirection: TextDirection.rtl, child: home),
    ),
  );

  testWidgets('01، 04: «تذكرني» ظاهر، والبريد المحفوظ يُملأ (لا كلمة المرور)', (
    tester,
  ) async {
    await RememberMe(
      prefs,
    ).onSignedIn(uid: 'u0', email: 'saved@x.com', remember: true);
    final c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authRepositoryProvider.overrideWithValue(auth),
      ],
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(app(c, const EmailLoginScreen()));
    await tester.pump();

    expect(find.text('تذكرني'), findsOneWidget);
    expect(find.text('saved@x.com'), findsOneWidget);
    final box = tester.widget<Checkbox>(find.byType(Checkbox));
    expect(box.value, isTrue);
  });

  testWidgets('05: دخول مع إلغاء «تذكرني»: لا بريد محفوظ والجلسة مؤقتة', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authRepositoryProvider.overrideWithValue(auth),
      ],
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(app(c, const EmailLoginScreen()));
    await tester.pump();

    await tester.enterText(find.byType(TextField).at(0), 'a@x.com');
    await tester.enterText(find.byType(TextField).at(1), 'secret1');
    await tester.tap(find.byKey(const ValueKey('remember-me')));
    await tester.pump();
    await tester.tap(find.text('تسجيل الدخول').last);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    expect(auth.currentUserId, 'dev-user');
    final r = RememberMe(prefs);
    expect(r.rememberedEmail, isEmpty);
    expect(r.shouldEndOnColdStart('dev-user'), isTrue);
    for (final k in prefs.getKeys()) {
      expect(
        '${prefs.get(k)}',
        isNot(contains('secret1')),
        reason: 'كلمة المرور لا تُحفظ أبداً ($k)',
      );
    }
  });

  group('سلة المحطة', () {
    late _CountingOrders orders;

    Future<ProviderContainer> pumpCart(WidgetTester tester) async {
      tester.view.physicalSize = const Size(500, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final stations = DevStationRepository();
      await tester.runAsync(() async {
        await auth.registerWithEmail(email: 'a@x.com', password: 'secret1');
        await stations.saveStation(_station);
        await stations.saveProduct(_station.id, _product);
      });
      orders = _CountingOrders();
      final c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authRepositoryProvider.overrideWithValue(auth),
          stationRepositoryProvider.overrideWithValue(stations),
          orderRepositoryProvider.overrideWithValue(orders),
          selectedAddressProvider.overrideWithValue(_address),
        ],
      );
      addTearDown(c.dispose);
      c.listen(authStateProvider, (_, _) {});
      c.listen(stationCartsProvider, (_, _) {});
      await tester.runAsync(() => c.read(authStateProvider.future));
      c.read(cartProvider(_station.id).notifier).setQuantity(_product, 2);
      return c;
    }

    testWidgets('26-28: الملاحظة والدفع تعود، ولا يُرسل أي طلب تلقائياً', (
      tester,
    ) async {
      final c = await pumpCart(tester);
      await c
          .read(localStoreProvider)
          .write(
            'dev-user',
            StoreNamespace.checkoutDraft,
            _station.id,
            const CheckoutDraft(
              note: 'اتصل قبل الوصول',
              payment: PaymentMethod.pos,
              acceptedDeliveryFee: 0.5,
            ).toJson(),
          );

      await tester.pumpWidget(app(c, const CartScreen(station: _station)));
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const ValueKey('restored-checkout-draft')),
        findsOneWidget,
      );
      expect(find.text('لديك طلب غير مكتمل'), findsOneWidget);
      expect(find.text('اتصل قبل الوصول'), findsOneWidget);
      expect(orders.placed, 0, reason: 'الاستعادة لا ترسل طلباً أبداً');

      // «البدء من جديد» يمسح اختيارات الإتمام ويُبقي السلة.
      await tester.tap(find.text('البدء من جديد'));
      await tester.pump();
      expect(find.text('اتصل قبل الوصول'), findsNothing);
      expect(c.read(cartProvider(_station.id)), hasLength(1));
      expect(
        c
            .read(localStoreProvider)
            .read('dev-user', StoreNamespace.checkoutDraft, _station.id),
        isNull,
      );
    });

    testWidgets('26: الكتابة في الملاحظة تُحفظ تدريجياً', (tester) async {
      final c = await pumpCart(tester);
      await tester.pumpWidget(app(c, const CartScreen(station: _station)));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('restored-checkout-draft')),
        findsNothing,
      );

      await tester.enterText(
        find.widgetWithText(TextField, 'ملاحظة للسائق (اختياري)'),
        'الطابق 3',
      );
      await tester.pump(const Duration(milliseconds: 500));
      final saved = c
          .read(localStoreProvider)
          .read('dev-user', StoreNamespace.checkoutDraft, _station.id);
      expect(saved?.data['note'], 'الطابق 3');
    });

    testWidgets('34: رسوم توصيل تغيّرت منذ المسودة تُعرض للمراجعة قبل الطلب', (
      tester,
    ) async {
      final c = await pumpCart(tester);
      await c
          .read(localStoreProvider)
          .write(
            'dev-user',
            StoreNamespace.checkoutDraft,
            _station.id,
            const CheckoutDraft(note: 'x', acceptedDeliveryFee: 0.25).toJson(),
          );
      await tester.pumpWidget(app(c, const CartScreen(station: _station)));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('راجعها ووافق عليها'), findsOneWidget);
    });
  });
}
