import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/notifications/notifications_service.dart';
import '../../auth/application/auth_providers.dart';
import '../../onboarding/application/onboarding_providers.dart';
import '../domain/app_alert.dart';

/// يُهيّأ في [main] بنسخة مُهيّأة من خدمة الإشعارات.
final notificationsServiceProvider = Provider<NotificationsService>(
  (ref) => throw UnimplementedError('notificationsServiceProvider غير مهيّأ'),
);

/// تنبيهات المستخدم الحالي، محفوظة على الجهاز.
final alertsProvider =
    NotifierProvider<AlertsNotifier, List<AppAlert>>(AlertsNotifier.new);

class AlertsNotifier extends Notifier<List<AppAlert>> {
  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);
  late String _key;

  @override
  List<AppAlert> build() {
    // مراقبة المستخدم الحالي: تتبدّل قائمة التنبيهات عند تبديل الحساب.
    final uid = ref.watch(authStateProvider).value ?? 'anon';
    _key = 'app_alerts_$uid';
    final raw = _prefs.getStringList(_key) ?? const [];
    final list = raw
        .map((s) => AppAlert.fromMap(jsonDecode(s) as Map<String, dynamic>))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  Future<void> add(AppAlert alert) async {
    if (state.any((a) => a.id == alert.id)) return; // منع التكرار
    final next = [alert, ...state];
    state = next;
    await _persist(next);
  }

  /// حذف تنبيه واحد بمعرّفه.
  Future<void> remove(String id) async {
    final next = state.where((a) => a.id != id).toList();
    if (next.length == state.length) return;
    state = next;
    await _persist(next);
  }

  /// حذف عدة تنبيهات دفعة واحدة (التحديد المتعدد).
  Future<void> removeAll(Iterable<String> ids) async {
    final drop = ids.toSet();
    final next = state.where((a) => !drop.contains(a.id)).toList();
    if (next.length == state.length) return;
    state = next;
    await _persist(next);
  }

  /// إرجاع تنبيهات محذوفة (زر «تراجع»).
  Future<void> restore(List<AppAlert> alerts) async {
    final have = {for (final a in state) a.id};
    final next = [
      ...state,
      for (final a in alerts)
        if (!have.contains(a.id)) a,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    state = next;
    await _persist(next);
  }

  Future<void> markAllRead() async {
    if (state.every((a) => a.read)) return;
    final next = [for (final a in state) a.copyWith(read: true)];
    state = next;
    await _persist(next);
  }

  Future<void> clear() async {
    state = const [];
    await _prefs.remove(_key);
  }

  Future<void> _persist(List<AppAlert> list) async {
    await _prefs.setStringList(
      _key,
      [for (final a in list) jsonEncode(a.toMap())],
    );
  }
}

/// عدد التنبيهات غير المقروءة (لشارة العدّاد).
final unreadAlertsCountProvider = Provider<int>(
  (ref) => ref.watch(alertsProvider).where((a) => !a.read).length,
);

const _kNotificationsEnabledKey = 'notifications_enabled';

/// تفضيل تشغيل/إيقاف الإشعارات، محفوظ على الجهاز. عند الإيقاف لا تظهر
/// إشعارات منبثقة (يبقى سجلها في مركز التنبيهات).
final notificationsEnabledProvider =
    NotifierProvider<NotificationsEnabledNotifier, bool>(
  NotificationsEnabledNotifier.new,
);

class NotificationsEnabledNotifier extends Notifier<bool> {
  @override
  bool build() =>
      ref.watch(sharedPreferencesProvider).getBool(_kNotificationsEnabledKey) ??
      true;

  Future<void> set(bool value) async {
    await ref
        .read(sharedPreferencesProvider)
        .setBool(_kNotificationsEnabledKey, value);
    state = value;
  }
}
