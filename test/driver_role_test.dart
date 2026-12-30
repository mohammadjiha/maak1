import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:maak/src/features/drivers/presentation/driver_home_screen.dart';
import 'package:maak/src/features/drivers/application/driver_providers.dart';
import 'package:maak/src/features/drivers/data/driver_repository.dart';
import 'package:maak/src/features/drivers/domain/station_driver.dart';
import 'package:maak/src/features/chat/application/chat_providers.dart';
import 'package:maak/src/features/chat/domain/chat_message.dart';
import 'package:maak/src/features/orders/data/order_repository.dart';
import 'package:maak/src/features/orders/domain/order.dart';

Order _order(
  String id,
  OrderStatus status, {
  String customer = 'c1',
  String summary = 'شارع 1 — زهران، عمّان',
}) => Order(
  id: id,
  customerId: customer,
  stationId: 's1',
  stationName: 'S1',
  items: const [OrderItem(productId: 'p', name: 'ماء', price: 1, quantity: 2)],
  deliveryFee: 0,
  status: status,
  addressLabel: 'المنزل',
  addressSummary: summary,
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  group('محادثة الطلب بثلاثة أطراف', () {
    test('دور المندوب يُحفظ ويُقرأ، واسم كل دور فوق فقاعته', () {
      const m = ChatMessage(
          id: '', senderId: 'd1', role: ChatRole.driver, text: 'قريب');
      expect(m.toMap()['role'], 'driver');
      expect(ChatMessage.fromMap('x', m.toMap()).role, ChatRole.driver);
      expect(ChatRole.driver.label, 'المندوب');
      expect(ChatRole.owner.label, 'المحطة');
      expect(ChatRole.customer.label, 'العميل');
    });
  });

  group('دعوات المندوبين', () {
    test('دعوة لمرة واحدة: ينضم بها مندوب واحد فقط', () async {
      final repo = DevDriverRepository();
      final code = await repo.createInvite('s1', 'o1');
      expect(code.length, 8);

      final station = await repo.join(
        code: code.toLowerCase(),
        uid: 'd1',
        name: 'أحمد',
        phone: '079',
      );
      expect(station, 's1');
      expect(repo.links['d1'], 's1');
      final d = await repo.watchDriver('s1', 'd1').first;
      expect(d?.active, isTrue);

      expect(
        () => repo.join(code: code, uid: 'd2', name: 'x', phone: ''),
        throwsA(isA<InviteException>()),
      );
      expect(
        () => repo.join(code: 'WRONG123', uid: 'd2', name: 'x', phone: ''),
        throwsA(isA<InviteException>()),
      );
    });

    test('الإيقاف والترك', () async {
      final repo = DevDriverRepository();
      final code = await repo.createInvite('s1', 'o1');
      await repo.join(code: code, uid: 'd1', name: 'أحمد', phone: '');
      await repo.setActive('s1', 'd1', false);
      expect((await repo.watchDriver('s1', 'd1').first)?.active, isFalse);
      await repo.leave('s1', 'd1');
      expect(await repo.watchDriver('s1', 'd1').first, isNull);
      expect(repo.links.containsKey('d1'), isFalse);
    });

    test('رمز الدعوة بلا أحرف ملتبسة، ويُطبَّع ما يكتبه المندوب', () {
      for (var i = 0; i < 50; i++) {
        expect(generateInviteCode(), isNot(matches(RegExp('[O0I1]'))));
      }
      expect(normalizeInviteCode('abcd-efgh '), 'ABCDEFGH');
    });
  });

  group('الإسناد', () {
    late DevOrderRepository orders;

    setUp(() async {
      orders = DevOrderRepository();
      await orders.place(_order('a', OrderStatus.pending));
      await orders.place(_order('b', OrderStatus.preparing, customer: 'c2'));
      await orders.place(_order('c', OrderStatus.ready, customer: 'c3'));
    });

    test('لا إسناد قبل قبول الطلب', () async {
      expect(() => orders.assign('a', driverId: 'd1'), throwsException);
    });

    test('كل مندوب يرى ما أُسند إليه فقط', () async {
      await orders.assign('b', driverId: 'd1', driverName: 'أحمد');
      await orders.assign('c', driverId: 'd2', driverName: 'سامي');
      final d1 = await orders.watchForDriver('s1', 'd1').first;
      final d2 = await orders.watchForDriver('s1', 'd2').first;
      expect(d1.map((o) => o.id), ['b']);
      expect(d2.map((o) => o.id), ['c']);
      expect(d1.single.driverName, 'أحمد');
    });

    test('إعادة الإسناد تنقل الطلب وتمسح موقع المندوب السابق', () async {
      await orders.assign('c', driverId: 'd1');
      await orders.updateStatus('c', OrderStatus.onTheWay);
      await orders.updateDriverLocation('c', 31.9, 35.9);
      await orders.assign('c', driverId: 'd2');
      expect(await orders.watchForDriver('s1', 'd1').first, isEmpty);
      final now = (await orders.watchOne('c').first)!;
      expect(now.assignedDriverId, 'd2');
      expect(now.driverLat, isNull);
    });

    test('إلغاء الإسناد لا يُبقي اسم المندوب السابق ورقمه للعميل', () async {
      await orders.assign('c', driverId: 'd1', driverName: 'أحمد',
          driverPhone: '0791111111');
      var now = (await orders.watchOne('c').first)!;
      expect(now.driverName, 'أحمد');
      expect(now.driverPhone, '0791111111');
      expect(customerOrderChatTitle(now), 'محطة S1 والمندوب أحمد');
      await orders.assign('c', driverId: '');
      now = (await orders.watchOne('c').first)!;
      expect(now.isAssigned, isFalse);
      expect(now.driverName, 'مندوب S1');
      expect(now.driverPhone, '');
      expect(customerOrderChatTitle(now), 'محطة S1');
    });

    test('تعذّر التوصيل يعيد الطلب «جاهز» بالسبب، ولا يُكمل غيره', () async {
      await orders.assign('b', driverId: 'd1');
      await orders.assign('c', driverId: 'd1');
      await orders.updateStatus('c', OrderStatus.onTheWay);
      await orders.reportDeliveryIssue('c', 'العميل لا يرد');
      final c = (await orders.watchOne('c').first)!;
      expect(c.status, OrderStatus.ready);
      expect(c.deliveryIssue, 'العميل لا يرد');
      expect((await orders.watchOne('b').first)!.status, OrderStatus.preparing);
      expect(() => orders.reportDeliveryIssue('b', 'x'), throwsException);
    });

    test('إكمال طلب في الجولة لا يُكمل الباقي', () async {
      for (final id in ['b', 'c']) {
        await orders.assign(id, driverId: 'd1');
      }
      await orders.updateStatus('b', OrderStatus.ready);
      for (final id in ['b', 'c']) {
        await orders.updateStatus(id, OrderStatus.onTheWay);
      }
      await orders.updateStatus('b', OrderStatus.arrived);
      await orders.markDelivered('b', by: 'driver');
      expect((await orders.watchOne('b').first)!.status, OrderStatus.delivered);
      expect((await orders.watchOne('c').first)!.status, OrderStatus.onTheWay);
    });
  });

  test('تجميع الطلبات حسب المنطقة من لقطة العنوان', () {
    expect(orderArea(_order('x', OrderStatus.ready)), 'زهران');
    expect(
      orderArea(_order('y', OrderStatus.ready, summary: 'عمّان')),
      'بدون منطقة',
    );
  });

  test('«جاهز» مسموح من الطريق (تعذّر التوصيل)', () {
    expect(
      OrderStatus.ready.allowedFrom,
      containsAll([OrderStatus.onTheWay, OrderStatus.arrived]),
    );
  });

  group('واجهة المندوب', () {
    Future<void> pump(
      WidgetTester tester, {
      StationDriver? record,
      List<Order> orders = const [],
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            myDriverStationIdProvider.overrideWithValue('s1'),
            myDriverRecordProvider.overrideWith((_) => Stream.value(record)),
            myDriverOrdersProvider.overrideWith((_) => Stream.value(orders)),
          ],
          child: const MaterialApp(home: DriverHomeScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('يعرض الطلبات المسندة وزر «ابدأ التوصيل»', (tester) async {
      await pump(
        tester,
        record: const StationDriver(uid: 'd1', name: 'أحمد'),
        orders: [
          _order('r1', OrderStatus.ready).copyWith(customerName: 'سارة'),
        ],
      );
      expect(find.text('الطلبات المسندة إليك'), findsOneWidget);
      expect(find.textContaining('سارة'), findsOneWidget);
      expect(find.text('ابدأ التوصيل'), findsOneWidget);
    });

    testWidgets('المندوب الموقوف لا يرى أي طلب', (tester) async {
      await pump(
        tester,
        record: const StationDriver(uid: 'd1', name: 'أحمد', active: false),
        orders: [_order('r1', OrderStatus.ready)],
      );
      expect(find.text('حسابك كمندوب موقوف مؤقتاً'), findsOneWidget);
      expect(find.text('ابدأ التوصيل'), findsNothing);
    });

    testWidgets('المندوب المحذوف يعود لحساب عادي', (tester) async {
      await pump(tester);
      expect(find.text('لم تعد مندوباً لهذه المحطة'), findsOneWidget);
    });

    testWidgets('المندوب يبدّل لوضع العميل بنفس حسابه، ويُحفظ اختياره', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authStateProvider.overrideWithValue(const AsyncData('d1')),
          myDriverStationIdProvider.overrideWithValue('s1'),
          myDriverRecordProvider.overrideWith(
            (_) => Stream.value(const StationDriver(uid: 'd1', name: 'أحمد')),
          ),
          myDriverOrdersProvider.overrideWith((_) => Stream.value(const [])),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: DriverHomeScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(container.read(driverCustomerModeProvider), isFalse);
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('التبديل لوضع العميل'));
      await tester.pumpAndSettle();
      expect(container.read(driverCustomerModeProvider), isTrue);
      expect(prefs.getBool('driver_customer_mode_d1'), isTrue);
    });
  });
}
