import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:maak/src/features/orders/domain/order.dart';
import 'package:maak/src/features/reports/application/reports_providers.dart';
import 'package:maak/src/features/reports/data/reports_local_cache.dart';
import 'package:maak/src/features/reports/domain/station_report.dart';
import 'package:maak/src/features/stations/domain/order_limits.dart';
import 'package:maak/src/features/stations/domain/product.dart';
import 'package:maak/src/features/stations/domain/station.dart';

Product _p(String id, {double price = 1, int min = 1, int max = 0}) => Product(
  id: id,
  name: 'منتج $id',
  description: '',
  price: price,
  category: ProductCategory.gallon,
  isAvailable: true,
  minQuantity: min,
  maxQuantity: max,
);

Station _s({
  int minUnits = 0,
  int maxUnits = 0,
  double minSub = 0,
  double maxSub = 0,
}) => Station(
  id: 's1',
  name: 'النقاء',
  city: 'عمّان',
  region: 'خلدا',
  latitude: 31.9,
  longitude: 35.9,
  rating: 0,
  ratingCount: 0,
  deliveryFee: 0.5,
  minOrderGallons: minUnits,
  etaMinFrom: 20,
  etaMinTo: 40,
  isOpen: true,
  isVerified: true,
  maxOrderUnits: maxUnits,
  minOrderSubtotal: minSub,
  maxOrderSubtotal: maxSub,
);

void main() {
  group('حدود الكمية لكل منتج', () {
    final a = _p('a', min: 2, max: 10);
    test('أقل وأقصى كمية', () {
      expect(productLimitViolations([(product: a, quantity: 2)]), isEmpty);
      expect(productLimitViolations([(product: a, quantity: 10)]), isEmpty);
      expect(
        productLimitViolations([(product: a, quantity: 1)]).single.message,
        contains('أقل كمية'),
      );
      expect(
        productLimitViolations([(product: a, quantity: 11)]).single.message,
        contains('أقصى كمية'),
      );
    });

    test('العدّاد: الإضافة الأولى بأقل كمية، ولا زيادة فوق الأقصى', () {
      expect(adjustQuantity(a, 0, 1), 2);
      expect(adjustQuantity(a, 9, 10), 10);
      expect(adjustQuantity(a, 10, 11), isNull);
      // «−» تحت الأدنى يحذف الصنف بدل إبقاء كمية غير مسموحة.
      expect(adjustQuantity(a, 2, 1), 0);
      expect(adjustQuantity(a, 5, 4), 4);
      // بلا حدود: سلوك العدّاد القديم.
      final plain = _p('p');
      expect(adjustQuantity(plain, 0, 1), 1);
      expect(adjustQuantity(plain, 1, 0), 0);
      expect(adjustQuantity(plain, 500, 501), isNull);
    });

    test('تحقق صاحب المحطة من الحدود (نفس قواعد الخادم)', () {
      expect(productLimitsError(1, 0), isNull);
      expect(productLimitsError(2, 10), isNull);
      expect(productLimitsError(5, 5), isNull);
      expect(productLimitsError(0, 0), isNotNull);
      expect(productLimitsError(5, 3), isNotNull);
      expect(productLimitsError(1, 501), isNotNull);
      expect(productLimitsError(501, 0), isNotNull);
      expect(productLimitsError(null, 0), isNotNull);
    });

    test('بلا حد أقصى لا يُكتب الحقل، والقراءة تعيد الحدود', () {
      expect(_p('x').toMap().containsKey('maxQuantity'), isFalse);
      expect(_p('x', max: 5).toMap()['maxQuantity'], 5);
      final back = Product.fromMap('x', _p('x', min: 3, max: 7).toMap());
      expect((back.minQuantity, back.maxQuantity), (3, 7));
      // منتج قديم بلا الحقول: بلا حدود خاصة.
      final legacy = Product.fromMap('y', {'name': 'قديم', 'price': 1});
      expect((legacy.minQuantity, legacy.maxQuantity), (1, 0));
    });
  });

  group('حدود الطلب للمحطة', () {
    test('عدد الوحدات (أدنى وأقصى) مستقل عن قيمة المنتجات', () {
      final s = _s(minUnits: 5, maxUnits: 50);
      expect(stationLimitViolations(s, units: 5, subtotal: 1), isEmpty);
      expect(stationLimitViolations(s, units: 4, subtotal: 100), hasLength(1));
      expect(stationLimitViolations(s, units: 51, subtotal: 1), hasLength(1));
    });

    test('قيمة المنتجات قبل التوصيل (أدنى وأقصى)', () {
      final s = _s(minSub: 4, maxSub: 20);
      expect(stationLimitViolations(s, units: 1, subtotal: 4), isEmpty);
      // 3.999999 من جمع الفاصلة العائمة = 4.00.
      expect(stationLimitViolations(s, units: 1, subtotal: 3.9999999), isEmpty);
      expect(stationLimitViolations(s, units: 1, subtotal: 3.99), hasLength(1));
      expect(
        stationLimitViolations(s, units: 1, subtotal: 20.01),
        hasLength(1),
      );
    });

    test('مجموع الطلب: حدود المنتجات ثم المحطة', () {
      final s = _s(minUnits: 5, minSub: 4);
      final v = orderLimitViolations(s, [
        (product: _p('a', price: 1, min: 2), quantity: 1),
        (product: _p('b', price: 1), quantity: 2),
      ]);
      expect(v.map((e) => e.productId), ['a', null, null]);
    });

    test('شروط المحطة كنص للعميل، وبلا حدود لا شيء', () {
      expect(stationOrderRules(_s()), isEmpty);
      expect(stationOrderRules(_s(minUnits: 5, maxSub: 30)), hasLength(2));
    });

    test('القراءة والكتابة تحفظ الحدود الجديدة', () {
      final back = Station.fromMap(
        's1',
        _s(minUnits: 3, maxUnits: 9, minSub: 4, maxSub: 25).toMap(),
      );
      expect(back.minOrderGallons, 3);
      expect(back.maxOrderUnits, 9);
      expect(back.minOrderSubtotal, 4);
      expect(back.maxOrderSubtotal, 25);
    });
  });

  group('لوحة المحطة: الصفر الحقيقي لا يختلط بالخطأ', () {
    late SharedPreferences prefs;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });

    ProviderContainer container(Stream<List<Order>> orders) {
      final c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authStateProvider.overrideWith((ref) => Stream.value('u1')),
          ownerStationIdProvider.overrideWithValue('s1'),
          ownerStationRatingProvider.overrideWithValue((rating: 0, count: 0)),
          storeVisitsProvider.overrideWithValue(null),
          stationOrdersProvider.overrideWith((ref) => orders),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    Future<AsyncValue<ReportView>> settle(ProviderContainer c) async {
      c.listen(stationReportProvider, (_, _) {});
      await c.read(authStateProvider.future);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      return c.read(stationReportProvider);
    }

    test('خطأ صلاحية بلا كاش = خطأ صريح، لا لوحة بأصفار', () async {
      final c = container(Stream.error(Exception('permission-denied')));
      final v = await settle(c);
      expect(v.hasError, isTrue);
    });

    test('خطأ مع كاش = آخر أرقام محفوظة موسومة بوقتها وبالخطأ', () async {
      await ReportsLocalCache(prefs).write(
        'u1',
        's1',
        ReportPeriod.month,
        StationReport.empty,
        at: DateTime.utc(2026, 10, 1, 8),
      );
      final c = container(Stream.error(Exception('unavailable')));
      final v = (await settle(c)).value!;
      expect(v.isStale, isTrue);
      expect(v.error, isNotNull);
      expect(v.cachedAt, DateTime.utc(2026, 10, 1, 8));
    });

    test('كاش محطة أخرى لا يظهر', () async {
      await ReportsLocalCache(
        prefs,
      ).write('u1', 'other', ReportPeriod.month, StationReport.empty);
      final c = container(Stream.error(Exception('unavailable')));
      expect((await settle(c)).hasError, isTrue);
    });

    test('بلا طلبات من الخادم = صفر حقيقي غير موسوم', () async {
      final c = container(Stream.value(const []));
      final v = (await settle(c)).value!;
      expect(v.isStale, isFalse);
      expect(v.error, isNull);
      expect(v.report.totalSales, 0);
    });
  });
}
