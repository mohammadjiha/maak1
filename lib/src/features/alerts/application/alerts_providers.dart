import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/notifications/notifications_service.dart';
import '../../auth/application/auth_providers.dart';
import '../../onboarding/application/onboarding_providers.dart';
import '../data/alerts_remote.dart';
import '../domain/app_alert.dart';

/// يُهيّأ في [main] بنسخة مُهيّأة من خدمة الإشعارات.
final notificationsServiceProvider = Provider<NotificationsService>(
  (ref) => throw UnimplementedError('notificationsServiceProvider غير مهيّأ'),
);

/// مصدر سجل التنبيهات على الحساب، أو null بلا Firebase (وضع التطوير
/// والاختبارات) فيبقى السجل على الجهاز وحده.
final alertsRemoteProvider = Provider<AlertsRemote?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return null;
  return FirestoreAlertsRemote(FirebaseFirestore.instance);
});

/// تنبيهات المستخدم الحالي.
///
/// المرجع هو سجلها على الحساب ([AlertsRemote])، فتنتقل مع المستخدم لأي
/// جهاز يدخل منه. نسخة على الجهاز تُعرض فوراً عند الفتح (وبلا إنترنت) إلى
/// أن تصل نسخة الحساب.
final alertsProvider = NotifierProvider<AlertsNotifier, List<AppAlert>>(
  AlertsNotifier.new,
);

class AlertsNotifier extends Notifier<List<AppAlert>> {
  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);
  late String _key;
  String? _uid;
  AlertsRemote? _remote;

  @override
  List<AppAlert> build() {
    // مراقبة المستخدم الحالي: تتبدّل قائمة التنبيهات عند تبديل الحساب.
    final uid = ref.watch(authStateProvider).value;
    _uid = uid;
    _key = 'app_alerts_${uid ?? 'anon'}';
    _remote = uid == null ? null : ref.watch(alertsRemoteProvider);
    final local = _readLocal();

    final remote = _remote;
    if (remote != null && uid != null) {
      var first = true;
      final sub = remote.watch(uid).listen((list) {
        if (first) {
          first = false;
          _migrateLocal(remote, uid, local, list);
        }
        // سجل الحساب هو المرجع؛ ما رُفع للتو من الجهاز يظهر فيه فوراً
        // لأن Firestore يضمّ الكتابات المعلّقة إلى اللقطة.
        final known = {for (final a in list) a.id};
        final next = [
          ...list,
          if (!_migrated(uid))
            for (final a in local)
              if (!known.contains(a.id)) a,
        ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        state = next;
        _persistLocal(next);
      }, onError: (Object e) => debugPrint('تعذّرت مزامنة التنبيهات: $e'));
      ref.onDispose(sub.cancel);
    }
    return local;
  }

  List<AppAlert> _readLocal() {
    final raw = _prefs.getStringList(_key) ?? const [];
    return raw
        .map((s) => AppAlert.fromMap(jsonDecode(s) as Map<String, dynamic>))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  String _migratedKey(String uid) => 'app_alerts_synced_$uid';
  bool _migrated(String uid) => _prefs.getBool(_migratedKey(uid)) ?? false;

  /// أول مزامنة على جهاز كان يحفظ التنبيهات محلياً فقط (قبل هذا الإصدار):
  /// نرفع ما ليس على الحساب، مرة واحدة، فينتقل سجله القديم معه أيضاً.
  void _migrateLocal(
    AlertsRemote remote,
    String uid,
    List<AppAlert> local,
    List<AppAlert> onAccount,
  ) {
    if (_migrated(uid)) return;
    final known = {for (final a in onAccount) a.id};
    final missing = [
      for (final a in local)
        if (!known.contains(a.id)) a,
    ];
    if (missing.isEmpty) {
      _prefs.setBool(_migratedKey(uid), true);
      return;
    }
    remote
        .upsert(uid, missing)
        .then<void>((_) => _prefs.setBool(_migratedKey(uid), true))
        .catchError(
          (Object e) => debugPrint('تعذّر رفع التنبيهات القديمة: $e'),
        );
  }

  /// يرسل تغييراً لسجل الحساب دون انتظار: بلا إنترنت يبقى معلّقاً لدى
  /// Firestore ويُرسل حين يعود الاتصال، والواجهة تحدّثت مسبقاً.
  void _sync(Future<void> Function(AlertsRemote remote, String uid) op) {
    final remote = _remote;
    final uid = _uid;
    if (remote == null || uid == null) return;
    op(
      remote,
      uid,
    ).catchError((Object e) => debugPrint('تعذّر تحديث سجل التنبيهات: $e'));
  }

  Future<void> add(AppAlert alert) async {
    if (state.any((a) => a.id == alert.id)) return; // منع التكرار
    final next = [alert, ...state];
    state = next;
    _sync((r, uid) => r.upsert(uid, [alert]));
    await _persistLocal(next);
  }

  /// حذف تنبيه واحد بمعرّفه.
  Future<void> remove(String id) => removeAll([id]);

  /// حذف عدة تنبيهات دفعة واحدة (التحديد المتعدد).
  Future<void> removeAll(Iterable<String> ids) async {
    final drop = ids.toSet();
    final next = state.where((a) => !drop.contains(a.id)).toList();
    if (next.length == state.length) return;
    state = next;
    _sync((r, uid) => r.delete(uid, drop));
    await _persistLocal(next);
  }

  /// إرجاع تنبيهات محذوفة (زر «تراجع»).
  Future<void> restore(List<AppAlert> alerts) async {
    final have = {for (final a in state) a.id};
    final back = [
      for (final a in alerts)
        if (!have.contains(a.id)) a,
    ];
    if (back.isEmpty) return;
    final next = [...state, ...back]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    state = next;
    _sync((r, uid) => r.upsert(uid, back));
    await _persistLocal(next);
  }

  Future<void> markAllRead() async {
    final unread = [
      for (final a in state)
        if (!a.read) a.id,
    ];
    if (unread.isEmpty) return;
    final next = [for (final a in state) a.copyWith(read: true)];
    state = next;
    _sync((r, uid) => r.markRead(uid, unread));
    await _persistLocal(next);
  }

  Future<void> clear() async {
    state = const [];
    _sync((r, uid) => r.clear(uid));
    await _prefs.remove(_key);
  }

  Future<void> _persistLocal(List<AppAlert> list) async {
    await _prefs.setStringList(_key, [
      for (final a in list) jsonEncode(a.toMap()),
    ]);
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
