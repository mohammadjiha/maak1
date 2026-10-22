import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/core/notifications/notifications_service.dart';
import 'package:maak/src/core/notifications/push_service.dart';
import 'package:maak/src/features/alerts/application/alerts_providers.dart';
import 'package:maak/src/features/alerts/domain/app_alert.dart';
import 'package:maak/src/features/alerts/presentation/order_alerts_listener.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:maak/src/features/orders/domain/order.dart';
import 'package:maak/src/features/reports/application/reports_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// يسجّل الإشعارات المنبثقة بدل عرضها.
class _FakeNotifications extends NotificationsService {
  final shown = <({String title, String? payload})>[];

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async =>
      shown.add((title: title, payload: payload));
}

Order _order(
  String id, {
  OrderStatus status = OrderStatus.pending,
  String? cancelledBy,
  String? deliveredBy,
  DateTime? editedAt,
  double price = 1,
}) =>
    Order(
      id: id,
      customerId: 'cust',
      customerName: 'سامي',
      stationId: 'st1',
      stationName: 'النبع',
      items: [
        OrderItem(productId: 'p', name: 'مياه', price: price, quantity: 1),
      ],
      deliveryFee: 0,
      status: status,
      addressLabel: 'البيت',
      addressSummary: 'عمّان',
      createdAt: DateTime.now(),
      cancelledBy: cancelledBy,
      deliveredBy: deliveredBy,
      editedAt: editedAt,
    );

void main() {
  group('حمولة فتح الشاشة من إشعار الخادم', () {
    test('كل نوع يفتح شاشته', () {
      expect(PushService.payloadOf(const {'type': 'order', 'orderId': 'o1'}),
          'order:o1');
      expect(
          PushService.payloadOf(const {'type': 'orderChat', 'orderId': 'o1'}),
          'orderChat:o1');
      expect(
        PushService.payloadOf(const {
          'type': 'stationChat',
          'stationId': 's1',
          'customerId': 'c1',
          'name': 'محطة: النبع',
        }),
        'stationChat:s1:c1:محطة: النبع',
      );
      expect(
        PushService.payloadOf(
            const {'type': 'admin', 'section': 'kyc', 'id': 's1'}),
        'admin:kyc:s1',
      );
      expect(PushService.payloadOf(const {'type': 'admin', 'section': ''}),
          isNull);
    });

    test('بيانات ناقصة لا تفتح شيئاً', () {
      expect(PushService.payloadOf(const {'type': 'order'}), isNull);
      expect(
          PushService.payloadOf(const {'type': 'stationChat', 'stationId': 's'}),
          isNull);
      expect(PushService.payloadOf(const {'type': 'unknown', 'orderId': 'o'}),
          isNull);
    });
  });

  group('تنبيه مركز التنبيهات', () {
    test('تنبيه الطلب يفتح الطلب، والوجهة الصريحة تتقدّم وتُحفظ', () {
      final a = AppAlert(
        id: 'x',
        kind: AlertKind.accepted,
        title: 't',
        body: 'b',
        createdAt: DateTime(2026),
        orderId: 'o1',
      );
      expect(a.payload, 'order:o1');

      final t = AppAlert.fromMap(AppAlert(
        id: 'y',
        kind: AlertKind.support,
        title: 't',
        body: 'b',
        createdAt: DateTime(2026),
        target: 'ticket:t1',
      ).toMap());
      expect(t.payload, 'ticket:t1');
      expect(t.copyWith(read: true).payload, 'ticket:t1');
    });

    test('وقت تعديل الطلب يُحفظ ويُقرأ', () {
      final at = DateTime.utc(2026, 10, 22, 18);
      final o = Order.fromMap('o1', _order('o1', editedAt: at).toMap());
      expect(o.editedAt, at);
      expect(o.copyWith(note: 'x').editedAt, at);
    });
  });

  group('تنبيهات صاحب المحطة', () {
    late StreamController<List<Order>> orders;
    late _FakeNotifications notifications;
    late ProviderContainer container;

    Future<void> pump(WidgetTester tester, {Map<String, Object>? prefs}) async {
      SharedPreferences.setMockInitialValues(prefs ?? {});
      final sp = await SharedPreferences.getInstance();
      orders = StreamController<List<Order>>();
      notifications = _FakeNotifications();
      await tester.pumpWidget(ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(sp),
          notificationsServiceProvider.overrideWithValue(notifications),
          authStateProvider.overrideWith((ref) => Stream.value('owner1')),
          stationOrdersProvider.overrideWith((ref) => orders.stream),
        ],
        child: const MaterialApp(
          home: OwnerAlertsListener(child: SizedBox()),
        ),
      ));
      container = ProviderScope.containerOf(
          tester.element(find.byType(OwnerAlertsListener)));
      // نقرأ الحساب أولاً كي تُكتب المفاتيح باسمه.
      container.listen(authStateProvider, (_, _) {});
      await tester.pump();
    }

    Future<void> emit(WidgetTester tester, List<Order> list) async {
      orders.add(list);
      await tester.pump();
      await tester.pump();
    }

    List<String> alertIds() =>
        [for (final a in container.read(alertsProvider)) a.id];

    testWidgets('أول تشغيل على الجهاز: الطلبات الحالية بلا تنبيه', (t) async {
      await pump(t);
      await emit(t, [_order('o1')]);
      expect(alertIds(), isEmpty);
      expect(notifications.shown, isEmpty);
    });

    testWidgets('طلب جديد وتعديله وإلغاؤه: تنبيه واحد لكلٍّ مع فتح الطلب',
        (t) async {
      await pump(t, prefs: {'owner_seeded_owner1': true});
      await emit(t, const []);

      await emit(t, [_order('o1')]);
      expect(notifications.shown.single.title, 'طلب جديد');
      expect(notifications.shown.single.payload, 'order:o1');

      // نفس اللقطة مرة أخرى لا تكرّر.
      await emit(t, [_order('o1')]);
      expect(notifications.shown, hasLength(1));

      await emit(t, [
        _order('o1', price: 2, editedAt: DateTime.now().toUtc()),
      ]);
      expect(notifications.shown.last.title, 'عدّل العميل طلبه');

      await emit(t, [
        _order('o1', status: OrderStatus.cancelled, cancelledBy: 'customer'),
      ]);
      expect(notifications.shown.last.title, 'ألغى العميل طلبه');
      expect(notifications.shown, hasLength(3));
      expect(alertIds(), hasLength(3));
    });

    testWidgets('ما فات والتطبيق مغلق يدخل المركز بلا إشعار منبثق ثانٍ',
        (t) async {
      await pump(t, prefs: {
        'owner_seeded_owner1': true,
        'owner_status_owner1_o1': 'pending',
      });
      // أول لقطة بعد الفتح: الإلغاء والطلب الجديد حدثا وهو مغلق.
      await emit(t, [
        _order('o1', status: OrderStatus.cancelled, cancelledBy: 'system'),
        _order('o2'),
      ]);
      expect(notifications.shown, isEmpty);
      expect(alertIds(), containsAll(['scancel_o1', 'new_o2']));
    });
  });
}
