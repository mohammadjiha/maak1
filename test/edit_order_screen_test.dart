// تعديل الطلب: ما يكتبه العميل قبل الحفظ مباشرة يُحفظ، والصنف الذي حذفته
// المحطة يُحذف من الطلب، والرجوع من «عناويني» لا يغيّر عنوان الطلب.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/addresses/application/address_providers.dart';
import 'package:maak/src/features/addresses/domain/address.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:maak/src/features/orders/application/order_providers.dart';
import 'package:maak/src/features/orders/data/order_repository.dart';
import 'package:maak/src/features/orders/domain/order.dart';
import 'package:maak/src/features/orders/presentation/edit_order_screen.dart';
import 'package:maak/src/features/stations/application/station_providers.dart';
import 'package:maak/src/features/stations/data/station_repository.dart';
import 'package:maak/src/features/stations/domain/product.dart';
import 'package:maak/src/features/stations/domain/station.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Orders extends DevOrderRepository {
  Order? saved;

  @override
  Future<void> update(String orderId, Order order) async => saved = order;
}

class _Stations extends DevStationRepository {
  _Stations(this.products);
  final List<Product> products;

  @override
  Stream<List<Product>> watchProducts(String stationId) =>
      Stream.value(products);

  // لا محطة = لا حدود طلب: خارج موضوع هذا الاختبار.
  @override
  Future<Station?> fetchStation(String stationId) async => null;
}

const _water = Product(
  id: 'p1',
  name: 'مياه',
  description: '',
  price: 2,
  category: ProductCategory.gallon,
  imageUrl: '',
  isAvailable: true,
  floorDeliveryAvailable: true,
  floorDeliveryFee: 1,
);

const _order = Order(
  id: 'o1',
  customerId: 'c1',
  stationId: 's1',
  stationName: 'محطة',
  items: [
    OrderItem(productId: 'p1', name: 'مياه', price: 2, quantity: 2),
    OrderItem(productId: 'gone', name: 'صنف محذوف', price: 3, quantity: 1),
  ],
  deliveryFee: 0,
  status: OrderStatus.pending,
  addressLabel: 'العمل',
  addressSummary: 'عمّان، زهران',
  latitude: 31.95,
  longitude: 35.91,
);

const _home = Address(
  id: 'a1',
  label: 'المنزل',
  city: 'العاصمة',
  district: 'قصبة عمان',
  region: 'زهران',
  latitude: 32.1,
  longitude: 36.1,
  isDefault: true,
);

void main() {
  late SharedPreferences prefs;
  late _Orders orders;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    orders = _Orders();
  });

  Future<void> open(WidgetTester tester, {Order order = _order}) async {
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        orderRepositoryProvider.overrideWithValue(orders),
        stationRepositoryProvider.overrideWithValue(_Stations([_water])),
        addressesProvider.overrideWith((_) => Stream.value(const [_home])),
      ],
      child: MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => EditOrderScreen(order: order))),
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
  }

  Order onlyWater() => _order.copyWith(items: [_order.items.first]);

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('تحديث الطلب'));
    await tester.pumpAndSettle();
  }

  testWidgets('ملاحظة كُتبت قبل الحفظ مباشرة تُحفظ', (tester) async {
    await open(tester, order: onlyWater());
    await tester.enterText(find.byType(TextField).last, 'اتصل قبل الوصول');
    await save(tester);
    expect(orders.saved?.note, 'اتصل قبل الوصول');
  });

  testWidgets('توصيل للطوابق: يُحفظ الرقم المكتوب، ولا يُحفظ بلا رقم',
      (tester) async {
    await open(tester, order: onlyWater());
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await save(tester);
    expect(orders.saved, isNull);
    expect(find.text('اكتب رقم الطابق أو ألغِ التوصيل للطوابق.'),
        findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '4');
    await save(tester);
    // رسوم الطابق جديدة على الطلب: يوافق عليها العميل أولاً.
    await tester.tap(find.text('حفظ بالأسعار الجديدة'));
    await tester.pumpAndSettle();
    expect(orders.saved?.floorNumber, '4');
    expect(orders.saved?.floorFee, 1);
  });

  testWidgets('صنف حذفته المحطة يُحذف من الطلب بلا خطأ', (tester) async {
    await open(tester);
    await tester.tap(find.byIcon(Icons.delete_outline).last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('صنف محذوف'), findsNothing);
    await save(tester);
    expect(orders.saved?.items.map((i) => i.productId), ['p1']);
  });

  testWidgets('الرجوع من «عناويني» بلا تأكيد يُبقي عنوان الطلب',
      (tester) async {
    await open(tester, order: onlyWater());
    await tester.tap(find.text('تعديل'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await save(tester);
    expect(orders.saved?.addressLabel, 'العمل');
    expect(orders.saved?.latitude, 31.95);
  });

  testWidgets('تأكيد عنوان جديد يغيّر العنوان وموقعه معاً', (tester) async {
    await open(tester, order: onlyWater());
    await tester.tap(find.text('تعديل'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد العنوان'));
    await tester.pumpAndSettle();
    await save(tester);
    expect(orders.saved?.addressLabel, 'المنزل');
    expect(orders.saved?.latitude, 32.1);
  });
}
