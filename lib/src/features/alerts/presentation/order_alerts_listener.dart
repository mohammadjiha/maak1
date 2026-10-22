import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../onboarding/application/onboarding_providers.dart';
import '../../orders/application/order_providers.dart';
import '../../orders/domain/order.dart';
import '../../reports/application/reports_providers.dart';
import '../application/alerts_providers.dart';
import '../domain/app_alert.dart';

/// يستمع لطلبات محطة صاحب الحساب لحظياً، ويطلق تنبيهاً + إشعاراً محلياً عند
/// وصول طلب جديد. يُلفّ حول محتوى لوحة صاحب المحطة.
class OwnerAlertsListener extends ConsumerStatefulWidget {
  const OwnerAlertsListener({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<OwnerAlertsListener> createState() =>
      _OwnerAlertsListenerState();
}

class _OwnerAlertsListenerState extends ConsumerState<OwnerAlertsListener> {
  bool _seeded = false;

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<List<Order>>>(
      stationOrdersProvider,
      (_, next) => next.whenData(_handle),
    );
    return widget.child;
  }

  void _handle(List<Order> orders) {
    final prefs = ref.read(sharedPreferencesProvider);
    final uid = ref.read(authStateProvider).value ?? 'anon';

    // أول لقطة: علّم الطلبات الحالية كمعروفة دون إشعار.
    if (!_seeded) {
      for (final o in orders) {
        prefs.setBool('owner_seen_${uid}_${o.id}', true);
        prefs.setString('owner_status_${uid}_${o.id}', o.status.name);
      }
      _seeded = true;
      return;
    }

    // تغيّرات يُحدثها العميل: إلغاء قبل القبول، أو تأكيد الاستلام.
    for (final o in orders) {
      final key = 'owner_status_${uid}_${o.id}';
      final previous = prefs.getString(key);
      if (previous == o.status.name) continue;
      prefs.setString(key, o.status.name);
      if (previous == null) continue; // أول مرة نراه: بلا إشعار.

      AppAlert? alert;
      if (o.status == OrderStatus.cancelled && o.cancelledByCustomer) {
        alert = AppAlert(
          id: 'ccancel_${o.id}',
          kind: AlertKind.cancelled,
          title: 'ألغى العميل طلبه',
          body: 'ألغى ${o.customerName.isEmpty ? 'العميل' : o.customerName} '
              'الطلب ${o.displayNumber}',
          createdAt: DateTime.now(),
          orderId: o.id,
        );
      } else if (o.status == OrderStatus.delivered &&
          o.deliveredBy != 'station') {
        alert = AppAlert(
          id: 'cdeliv_${o.id}',
          kind: AlertKind.delivered,
          title: 'أكّد العميل الاستلام',
          body: 'اكتمل الطلب ${o.displayNumber} بقيمة '
              '${o.total.toStringAsFixed(2)} د.أ',
          createdAt: DateTime.now(),
          orderId: o.id,
        );
      }
      if (alert != null) _notify(alert);
    }

    for (final o in orders.where((o) => o.status == OrderStatus.pending)) {
      final key = 'owner_seen_${uid}_${o.id}';
      if (prefs.getBool(key) ?? false) continue;
      prefs.setBool(key, true);

      _notify(AppAlert(
        id: 'new_${o.id}',
        kind: AlertKind.newOrder,
        title: 'طلب جديد',
        body: 'لديك طلب جديد بقيمة ${o.total.toStringAsFixed(2)} د.أ',
        createdAt: DateTime.now(),
        orderId: o.id,
      ));
    }
  }

  void _notify(AppAlert alert) {
    ref.read(alertsProvider.notifier).add(alert);
    if (ref.read(notificationsEnabledProvider)) {
      ref.read(notificationsServiceProvider).show(
            id: alert.notificationId,
            title: alert.title,
            body: alert.body,
          );
    }
  }
}

/// يستمع لطلبات العميل لحظياً، ويطلق تنبيهاً + إشعاراً عند تغيّر الحالة إلى
/// "في الطريق" أو "وصل" أو "تم التوصيل". يُلفّ حول محتوى لوحة العميل.
class CustomerAlertsListener extends ConsumerStatefulWidget {
  const CustomerAlertsListener({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<CustomerAlertsListener> createState() =>
      _CustomerAlertsListenerState();
}

class _CustomerAlertsListenerState
    extends ConsumerState<CustomerAlertsListener> {
  bool _seeded = false;

  static const _notable = {
    OrderStatus.preparing,
    OrderStatus.onTheWay,
    OrderStatus.arrived,
    OrderStatus.delivered,
    OrderStatus.cancelled,
  };

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<List<Order>>>(
      myOrdersProvider,
      (_, next) => next.whenData(_handle),
    );
    return widget.child;
  }

  void _handle(List<Order> orders) {
    final prefs = ref.read(sharedPreferencesProvider);
    final uid = ref.read(authStateProvider).value ?? 'anon';

    for (final o in orders) {
      final key = 'cust_status_${uid}_${o.id}';
      final previous = prefs.getString(key);
      if (previous == o.status.name) continue;
      final firstSeen = previous == null;
      prefs.setString(key, o.status.name);

      // في اللقطة الأولى أو لطلب لم نكن نعرفه، نبذر بلا إشعار.
      if (!_seeded || firstSeen) continue;
      if (!_notable.contains(o.status)) continue;
      // إلغاء العميل نفسه، أو تسليم أكّده هو: لا داعي لتنبيهه بما فعله.
      if (o.status == OrderStatus.cancelled && o.cancelledByCustomer) continue;
      if (o.status == OrderStatus.delivered && o.deliveredBy == 'customer') {
        continue;
      }

      final reason = (o.cancelReason ?? '').isEmpty ? '' : ' — ${o.cancelReason}';
      final (title, body, kind) = switch (o.status) {
        OrderStatus.preparing => (
            'قُبل طلبك',
            'محطة ${o.stationName} قبلت طلبك وبدأت تجهيزه',
            AlertKind.accepted,
          ),
        OrderStatus.cancelled => (
            o.cancelledBySystem ? 'أُلغي طلبك تلقائياً' : 'أُلغي طلبك',
            o.cancelledBySystem
                ? 'لم تردّ محطة ${o.stationName} في الوقت المحدد$reason'
                : 'ألغت محطة ${o.stationName} الطلب ${o.displayNumber}$reason',
            AlertKind.cancelled,
          ),
        OrderStatus.onTheWay => (
            'طلبك في الطريق',
            'مندوب ${o.stationName} في الطريق إليك',
            AlertKind.onTheWay,
          ),
        OrderStatus.arrived => (
            'وصل مندوب التوصيل',
            'أكّد استلامك للطلب من ${o.stationName}',
            AlertKind.arrived,
          ),
        OrderStatus.delivered => (
            'تم توصيل طلبك',
            'نتمنّى لك خدمة موفّقة من ${o.stationName}',
            AlertKind.delivered,
          ),
        _ => ('', '', AlertKind.general),
      };

      final alert = AppAlert(
        id: '${o.status.name}_${o.id}',
        kind: kind,
        title: title,
        body: body,
        createdAt: DateTime.now(),
        orderId: o.id,
      );
      ref.read(alertsProvider.notifier).add(alert);
      if (ref.read(notificationsEnabledProvider)) {
        ref.read(notificationsServiceProvider).show(
              id: alert.notificationId,
              title: alert.title,
              body: alert.body,
            );
      }
    }

    _seeded = true;
  }
}
