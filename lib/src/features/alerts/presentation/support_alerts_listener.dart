import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../support/application/ticket_providers.dart';
import '../../support/domain/ticket.dart';
import '../application/alerts_providers.dart';
import '../domain/app_alert.dart';

/// يستمع لتذاكر الدعم لحظياً ويطلق تنبيهاً + إشعاراً محلياً عند:
/// - رد جديد من الدعم (أو من المحطة) على تذكرة فتحها المستخدم.
/// - شكوى جديدة أو رسالة عميل على محطة صاحب الحساب.
///
/// يعمل والتطبيق مفتوح؛ الإشعار والتطبيق مغلق يصل عبر دالة الخادم.
class SupportAlertsListener extends ConsumerStatefulWidget {
  const SupportAlertsListener({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<SupportAlertsListener> createState() =>
      _SupportAlertsListenerState();
}

class _SupportAlertsListenerState extends ConsumerState<SupportAlertsListener> {
  // آخر نشاط معروف لكل تذكرة (لا نعيد التنبيه لنفس الرسالة).
  final _seenMine = <String, DateTime?>{};
  final _seenOwner = <String, DateTime?>{};
  bool _mineSeeded = false;
  bool _ownerSeeded = false;

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<List<Ticket>>>(
      myTicketsProvider,
      (_, next) => next.whenData(_onMine),
    );
    ref.listen<AsyncValue<List<Ticket>>>(
      ownerTicketsProvider,
      (_, next) => next.whenData(_onOwner),
    );
    return widget.child;
  }

  void _onMine(List<Ticket> tickets) {
    for (final t in tickets) {
      final before = _seenMine[t.id];
      _seenMine[t.id] = t.lastMessageAt;
      if (!_mineSeeded || t.lastMessageAt == null) continue;
      if (before != null && !t.lastMessageAt!.isAfter(before)) continue;
      if (!t.customerUnread) continue; // رسالتي أنا أو قرأتها
      final fromSupport = t.lastSenderRole == TicketRole.support;
      _notify(t.id, AppAlert(
        id: 'tk_${t.id}_${t.lastMessageAt!.millisecondsSinceEpoch}',
        kind: AlertKind.support,
        title: fromSupport
            ? 'رد جديد من الدعم الفني'
            : 'ردّت المحطة على شكواك',
        body: '${t.subject}: ${t.lastMessage}',
        createdAt: DateTime.now(),
      ));
    }
    _mineSeeded = true;
  }

  void _onOwner(List<Ticket> tickets) {
    final uid = ref.read(authStateProvider).value;
    for (final t in tickets) {
      final before = _seenOwner[t.id];
      final known = _seenOwner.containsKey(t.id);
      _seenOwner[t.id] = t.lastMessageAt ?? t.createdAt;
      if (!_ownerSeeded || t.customerId == uid) continue;
      if (t.lastSenderRole != TicketRole.customer) continue;
      final at = t.lastMessageAt ?? t.createdAt;
      if (known && (at == null || (before != null && !at.isAfter(before)))) {
        continue;
      }
      _notify(t.id, AppAlert(
        id: 'tko_${t.id}_${at?.millisecondsSinceEpoch ?? 0}',
        kind: AlertKind.support,
        title: known ? 'رسالة جديدة على شكوى' : 'شكوى جديدة على محطتك',
        body: '${t.customerName}: ${t.lastMessage}',
        createdAt: DateTime.now(),
      ));
    }
    _ownerSeeded = true;
  }

  void _notify(String ticketId, AppAlert alert) {
    ref.read(alertsProvider.notifier).add(alert);
    if (ref.read(notificationsEnabledProvider)) {
      ref.read(notificationsServiceProvider).show(
            id: alert.notificationId,
            title: alert.title,
            body: alert.body,
            payload: 'ticket:$ticketId',
          );
    }
  }
}
