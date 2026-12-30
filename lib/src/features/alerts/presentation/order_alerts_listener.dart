import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../onboarding/application/onboarding_providers.dart';
import '../../orders/application/order_providers.dart';
import '../../orders/domain/order.dart';
import '../../reports/application/reports_providers.dart';
import '../application/alerts_providers.dart';
import '../domain/app_alert.dart';

/// يسجّل [alert] في مركز التنبيهات، ويعرضه إشعاراً منبثقاً إن كان [popup]
/// والتطبيق ظاهراً والإشعارات مفعّلة.
///
/// والتطبيق في الخلفية يعرض النظام إشعار الخادم (FCM) لنفس الحدث؛ وفي
/// المقدمة يتجاهل PushService رسائل الطلبات والدعم لأن هذه المستمعات تعرضها.
/// هكذا يظهر كل حدث مرة واحدة فقط.
void raiseAlert(WidgetRef ref, AppAlert alert, {bool popup = true}) {
  ref.read(alertsProvider.notifier).add(alert);
  final state = WidgetsBinding.instance.lifecycleState;
  final visible = state == null ||
      state == AppLifecycleState.resumed ||
      state == AppLifecycleState.inactive;
  if (popup && visible && ref.read(notificationsEnabledProvider)) {
    ref.read(notificationsServiceProvider).show(
          id: alert.notificationId,
          title: alert.title,
          body: alert.body,
          payload: alert.payload,
        );
  }
}

/// آخر تغيّر حالة للطلب (أو وقت إنشائه).
DateTime? _lastChangeAt(Order o) {
  final at = o.statusHistory.isEmpty ? null : o.statusHistory.last.at;
  return at ?? o.createdAt;
}

/// حدث حصل للتو. تغيّر قديم يصل مع أول مزامنة بعد فتح التطبيق سبق أن عرضه
/// النظام من الخادم، فيدخل مركز التنبيهات بلا إشعار منبثق ثانٍ.
bool _fresh(DateTime? at) =>
    at == null || DateTime.now().difference(at).abs() < _freshWindow;

const _freshWindow = Duration(minutes: 10);

/// يستمع لطلبات محطة صاحب الحساب لحظياً، وينبّه عند: طلب جديد، تعديل العميل
/// لطلبه، إلغائه (من العميل أو تلقائياً أو من الإدارة)، وتأكيده الاستلام.
/// يُلفّ حول محتوى لوحة صاحب المحطة.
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
    // أول مرة على هذا الجهاز لهذا الحساب: الطلبات الحالية معروفة بلا تنبيه.
    final seededKey = 'owner_seeded_$uid';
    final firstRun = !(prefs.getBool(seededKey) ?? false);
    // أول لقطة بعد فتح التطبيق: ما فاته وهو مغلق يدخل مركز التنبيهات فقط.
    final live = _seeded;

    for (final o in orders) {
      final statusKey = 'owner_status_${uid}_${o.id}';
      final seenKey = 'owner_seen_${uid}_${o.id}';
      final editKey = 'owner_edit_${uid}_${o.id}';
      final previous = prefs.getString(statusKey);
      final seen = (prefs.getBool(seenKey) ?? false) || previous != null;
      final edit = o.editedAt?.toUtc().toIso8601String();
      final previousEdit = prefs.getString(editKey);
      if (previous != o.status.name) prefs.setString(statusKey, o.status.name);
      if (!seen) prefs.setBool(seenKey, true);
      if (edit != null && edit != previousEdit) prefs.setString(editKey, edit);
      if (firstRun) continue;

      if (!seen) {
        if (o.status == OrderStatus.pending) {
          final who = o.customerName.isEmpty ? '' : ' من ${o.customerName}';
          raiseAlert(
            ref,
            AppAlert(
              id: 'new_${o.id}',
              kind: AlertKind.newOrder,
              title: 'طلب جديد',
              body: 'طلب ${o.displayNumber}$who بقيمة '
                  '${o.total.toStringAsFixed(2)} د.أ — بانتظار قبولك',
              createdAt: DateTime.now(),
              orderId: o.id,
            ),
            popup: live && _fresh(o.createdAt),
          );
        }
        continue;
      }

      final popup = live && _fresh(_lastChangeAt(o));
      final reason =
          (o.cancelReason ?? '').isEmpty ? '' : ' — ${o.cancelReason}';
      if (previous != null && previous != o.status.name) {
        final alert = switch (o.status) {
          OrderStatus.cancelled when o.cancelledByCustomer => AppAlert(
              id: 'ccancel_${o.id}',
              kind: AlertKind.cancelled,
              title: 'ألغى العميل طلبه',
              body:
                  'ألغى ${o.customerName.isEmpty ? 'العميل' : o.customerName} '
                  'الطلب ${o.displayNumber}$reason',
              createdAt: DateTime.now(),
              orderId: o.id,
            ),
          OrderStatus.cancelled when o.cancelledBySystem => AppAlert(
              id: 'scancel_${o.id}',
              kind: AlertKind.cancelled,
              title: 'أُلغي طلب تلقائياً',
              body: 'لم يُقبل الطلب ${o.displayNumber} في الوقت المحدد',
              createdAt: DateTime.now(),
              orderId: o.id,
            ),
          OrderStatus.cancelled when o.cancelledByAdmin => AppAlert(
              id: 'acancel_${o.id}',
              kind: AlertKind.cancelled,
              title: 'ألغت الإدارة طلباً',
              body: 'أُلغي الطلب ${o.displayNumber}$reason',
              createdAt: DateTime.now(),
              orderId: o.id,
            ),
          OrderStatus.delivered when o.deliveredBy != 'station' => AppAlert(
              id: 'cdeliv_${o.id}',
              kind: AlertKind.delivered,
              title: switch (o.deliveredBy) {
                'driver' =>
                  'سلّم ${o.assignedDriverName.isEmpty ? 'المندوب' : o.assignedDriverName} الطلب',
                'admin' => 'أنهت الإدارة طلباً',
                _ => 'أكّد العميل الاستلام',
              },
              body: 'اكتمل الطلب ${o.displayNumber} بقيمة '
                  '${o.total.toStringAsFixed(2)} د.أ',
              createdAt: DateTime.now(),
              orderId: o.id,
            ),
          // تعذّر التوصيل: عاد الطلب «جاهز» من الطريق بسبب من المندوب.
          OrderStatus.ready
              when o.deliveryIssue.isNotEmpty &&
                  (previous == OrderStatus.onTheWay.name ||
                      previous == OrderStatus.arrived.name) =>
            AppAlert(
              id: 'issue_${o.id}_${o.statusHistory.length}',
              kind: AlertKind.cancelled,
              title: 'تعذّر توصيل طلب',
              body: '${o.displayNumber}: ${o.deliveryIssue}',
              createdAt: DateTime.now(),
              orderId: o.id,
            ),
          _ => null,
        };
        if (alert != null) raiseAlert(ref, alert, popup: popup);
      }

      // تعديل العميل لطلب ما يزال بانتظار القبول.
      if (o.status == OrderStatus.pending &&
          edit != null &&
          edit != previousEdit) {
        raiseAlert(
          ref,
          AppAlert(
            id: 'edit_${o.id}_$edit',
            kind: AlertKind.edited,
            title: 'عدّل العميل طلبه',
            body:
                '${o.customerName.isEmpty ? 'العميل' : o.customerName} عدّل '
                'الطلب ${o.displayNumber} — القيمة الآن '
                '${o.total.toStringAsFixed(2)} د.أ',
            createdAt: DateTime.now(),
            orderId: o.id,
          ),
          popup: live && _fresh(o.editedAt),
        );
      }
    }

    if (firstRun) prefs.setBool(seededKey, true);
    _seeded = true;
  }
}

/// يستمع لطلبات العميل لحظياً، ويطلق تنبيهاً + إشعاراً عند كل تغيّر حالة
/// يعنيه: قبول، في الطريق، وصل، تم التوصيل (من المحطة)، أو إلغاء.
/// يُلفّ حول محتوى لوحة العميل.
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
    OrderStatus.ready,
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
    final seededKey = 'cust_seeded_$uid';
    final firstRun = !(prefs.getBool(seededKey) ?? false);

    for (final o in orders) {
      final key = 'cust_status_${uid}_${o.id}';
      final previous = prefs.getString(key);
      if (previous == o.status.name) continue;
      prefs.setString(key, o.status.name);

      // أول مرة على هذا الجهاز، أو طلب لم نكن نعرفه (طلبه للتو): بلا تنبيه.
      if (firstRun || previous == null) continue;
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
            'محطة ${o.stationName} قبلت طلبك ${o.displayNumber} وبدأت تجهيزه',
            AlertKind.accepted,
          ),
        OrderStatus.ready
            when previous == OrderStatus.onTheWay.name ||
                previous == OrderStatus.arrived.name =>
          (
            'واجه المندوب مشكلة في توصيل طلبك',
            '${o.deliveryIssue.isEmpty ? 'تعذّر التوصيل' : o.deliveryIssue} — ستتواصل معك محطة ${o.stationName}',
            AlertKind.cancelled,
          ),
        OrderStatus.ready => (
            'طلبك جاهز للتوصيل',
            'جهّزت محطة ${o.stationName} طلبك ${o.displayNumber} وسيخرج للتوصيل قريباً',
            AlertKind.accepted,
          ),
        // رفض المحطة قبل القبول (لم يمرّ الطلب بالتجهيز) ≠ إلغاء بعده.
        OrderStatus.cancelled
            when o.cancelledByStation && previous == OrderStatus.pending.name =>
          (
            'تعذّر قبول طلبك',
            'لم تتمكن محطة ${o.stationName} من قبول الطلب ${o.displayNumber}$reason',
            AlertKind.cancelled,
          ),
        OrderStatus.cancelled => (
            o.cancelledBySystem ? 'أُلغي طلبك تلقائياً' : 'أُلغي طلبك',
            o.cancelledBySystem
                ? 'لم تردّ محطة ${o.stationName} في الوقت المحدد$reason'
                : o.cancelledByAdmin
                    ? 'ألغت إدارة غيث الطلب ${o.displayNumber}$reason'
                    : 'ألغت محطة ${o.stationName} الطلب ${o.displayNumber}$reason',
            AlertKind.cancelled,
          ),
        OrderStatus.onTheWay => (
            'طلبك في الطريق',
            'مندوب ${o.stationName} في الطريق إليك — تابعه على الخريطة',
            AlertKind.onTheWay,
          ),
        OrderStatus.arrived => (
            'وصل مندوب التوصيل',
            'أكّد استلامك للطلب من ${o.stationName}',
            AlertKind.arrived,
          ),
        OrderStatus.delivered => (
            'تم توصيل طلبك',
            o.deliveredBy == 'admin'
                ? 'سُجّل طلبك ${o.displayNumber} «تم التوصيل»'
                : o.deliveredBy == 'driver'
                    ? 'سلّمك المندوب الطلب ${o.displayNumber}'
                : 'أكّدت محطة ${o.stationName} تسليم الطلب ${o.displayNumber}',
            AlertKind.delivered,
          ),
        _ => ('', '', AlertKind.general),
      };

      raiseAlert(
        ref,
        AppAlert(
          id: '${o.status.name}_${o.id}',
          kind: kind,
          title: title,
          body: body,
          createdAt: DateTime.now(),
          orderId: o.id,
        ),
        // أول لقطة بعد فتح التطبيق: ما فاته وهو مغلق يدخل مركز التنبيهات فقط.
        popup: _seeded && _fresh(_lastChangeAt(o)),
      );
    }

    if (firstRun) prefs.setBool(seededKey, true);
    _seeded = true;
  }
}
