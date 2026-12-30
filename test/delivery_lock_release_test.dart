// الخروج من شاشة التوصيل يحرّر حجز الطلب ليتابعه جهاز آخر. كان التحرير يقرأ
// `ref` داخل dispose فيرمي Riverpod استثناءً ويبقى الطلب محجوزاً.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:maak/src/core/location/location_service.dart';
import 'package:maak/src/core/routing/route_service.dart';
import 'package:maak/src/features/drivers/application/driver_providers.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:maak/src/features/orders/application/order_providers.dart';
import 'package:maak/src/features/orders/data/order_repository.dart';
import 'package:maak/src/features/orders/domain/order.dart';
import 'package:maak/src/features/orders/presentation/batch_delivery_screen.dart';
import 'package:maak/src/features/orders/presentation/driver_delivery_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Orders extends DevOrderRepository {
  final claimed = <String>[];
  final released = <String>[];

  /// يؤخّر الحجز لمحاكاة شبكة بطيئة.
  Completer<bool>? gate;

  @override
  Future<bool> claimDelivery(String orderId, String deviceId) async {
    final ok = await (gate?.future ?? Future.value(true));
    if (ok) claimed.add(orderId);
    return ok;
  }

  @override
  Future<void> releaseDelivery(String orderId, String deviceId) async =>
      released.add(orderId);
}

class _NoLocation extends LocationService {
  const _NoLocation();

  @override
  Future<LocationResult> requestCurrentPosition() async =>
      const LocationDenied('لا موقع في الاختبار');
}

class _NoRoute extends RouteService {
  @override
  Future<RouteResult?> route(LatLng from, LatLng to) async => null;
}

const _order = Order(
  id: 'o1',
  customerId: 'c1',
  stationId: 's1',
  stationName: 'محطة',
  items: [OrderItem(productId: 'p', name: 'مياه', price: 1, quantity: 1)],
  deliveryFee: 0,
  status: OrderStatus.onTheWay,
  addressLabel: 'المنزل',
  addressSummary: 'عمّان',
  latitude: 31.95,
  longitude: 35.91,
);

void main() {
  late SharedPreferences prefs;
  late _Orders orders;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    orders = _Orders();
  });

  Widget app(Widget home) => ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          orderRepositoryProvider.overrideWithValue(orders),
          locationServiceProvider.overrideWithValue(const _NoLocation()),
          routeServiceProvider.overrideWithValue(_NoRoute()),
          orderStreamProvider('o1')
              .overrideWith((_) => Stream<Order?>.value(_order)),
          deliveryOrdersProvider
              .overrideWithValue(const AsyncValue.data([_order])),
        ],
        child: MaterialApp(home: home),
      );

  testWidgets('إغلاق شاشة التوصيل يحرّر الطلب بلا أخطاء', (tester) async {
    await tester.pumpWidget(app(const DriverDeliveryScreen(order: _order)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(orders.claimed, ['o1']);
    // الموقع مرفوض: الشاشة تقول ذلك وتعرض إعادة التشغيل.
    expect(find.text('الموقع متوقّف'), findsOneWidget);
    expect(find.text('تشغيل'), findsOneWidget);

    await tester.pumpWidget(app(const SizedBox()));
    expect(tester.takeException(), isNull);
    expect(orders.released, ['o1']);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('حجز اكتمل بعد إغلاق الشاشة يُحرَّر أيضاً', (tester) async {
    orders.gate = Completer<bool>();
    await tester.pumpWidget(app(const DriverDeliveryScreen(order: _order)));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(app(const SizedBox()));
    expect(orders.released, isEmpty);

    orders.gate!.complete(true);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    expect(orders.released, ['o1']);
  });

  testWidgets('إغلاق جولة التوصيل يحرّر طلباتها بلا أخطاء', (tester) async {
    await tester
        .pumpWidget(app(const BatchDeliveryScreen(orderIds: ['o1'])));
    await tester.pump(const Duration(milliseconds: 100));
    expect(orders.claimed, ['o1']);

    await tester.pumpWidget(app(const SizedBox()));
    expect(tester.takeException(), isNull);
    expect(orders.released, ['o1']);
    await tester.pump(const Duration(seconds: 10));
  });
}
