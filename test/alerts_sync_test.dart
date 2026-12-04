import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/alerts/application/alerts_providers.dart';
import 'package:maak/src/features/alerts/data/alerts_remote.dart';
import 'package:maak/src/features/alerts/domain/app_alert.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// سجل الحساب في الذاكرة، يُبثّ لكل جهاز يراقبه كما يفعل Firestore.
class _FakeAccount implements AlertsRemote {
  final docs = <String, Map<String, AppAlert>>{};
  final _changes = StreamController<void>.broadcast();

  List<AppAlert> _list(String uid) =>
      (docs[uid]?.values.toList() ?? <AppAlert>[])
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Stream<List<AppAlert>> watch(String uid, {int limit = 200}) async* {
    yield _list(uid);
    await for (final _ in _changes.stream) {
      yield _list(uid);
    }
  }

  void _changed() => _changes.add(null);

  @override
  Future<void> upsert(String uid, Iterable<AppAlert> alerts) async {
    final m = docs.putIfAbsent(uid, () => {});
    for (final a in alerts) {
      m[a.id] = a;
    }
    _changed();
  }

  @override
  Future<void> delete(String uid, Iterable<String> ids) async {
    for (final id in ids) {
      docs[uid]?.remove(id);
    }
    _changed();
  }

  @override
  Future<void> markRead(String uid, Iterable<String> ids) async {
    final m = docs[uid] ?? {};
    for (final id in ids) {
      final a = m[id];
      if (a != null) m[id] = a.copyWith(read: true);
    }
    _changed();
  }

  @override
  Future<void> clear(String uid) async {
    docs.remove(uid);
    _changed();
  }
}

AppAlert _alert(String id, {int minutesAgo = 0}) => AppAlert(
  id: id,
  kind: AlertKind.general,
  title: 'تنبيه $id',
  body: '',
  createdAt: DateTime(2026, 12, 4, 12).subtract(Duration(minutes: minutesAgo)),
);

/// جهاز (تلفون) عليه نسخة من التطبيق ومفاتيحه المحلية الخاصة.
Future<ProviderContainer> _phone(
  _FakeAccount account, {
  String uid = 'u1',
  Map<String, Object> prefs = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final sp = await SharedPreferences.getInstance();
  final c = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(sp),
      authStateProvider.overrideWith((ref) => Stream.value(uid)),
      alertsRemoteProvider.overrideWithValue(account),
    ],
  );
  addTearDown(c.dispose);
  c.listen(alertsProvider, (_, _) {});
  await c.read(authStateProvider.future);
  await _settle();
  return c;
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

List<String> _ids(ProviderContainer c) => [
  for (final a in c.read(alertsProvider)) a.id,
];

void main() {
  test('تلفون جديد بنفس الحساب: يظهر سجل الإشعارات كاملاً', () async {
    final account = _FakeAccount();
    final oldPhone = await _phone(account);
    await oldPhone
        .read(alertsProvider.notifier)
        .add(_alert('a', minutesAgo: 5));
    await oldPhone.read(alertsProvider.notifier).add(_alert('b'));
    await _settle();

    final newPhone = await _phone(account);
    expect(_ids(newPhone), ['b', 'a']);
  });

  test('الحذف والقراءة على جهاز يظهران على الآخر', () async {
    final account = _FakeAccount()
      ..docs['u1'] = {'a': _alert('a', minutesAgo: 5), 'b': _alert('b')};
    final p1 = await _phone(account);
    final p2 = await _phone(account);

    await p1.read(alertsProvider.notifier).remove('a');
    await p1.read(alertsProvider.notifier).markAllRead();
    await _settle();

    expect(_ids(p2), ['b']);
    expect(p2.read(unreadAlertsCountProvider), 0);
  });

  test('الحدث نفسه من جهازين يبقى تنبيهاً واحداً', () async {
    final account = _FakeAccount();
    final p1 = await _phone(account);
    final p2 = await _phone(account);
    await p1.read(alertsProvider.notifier).add(_alert('new_o1'));
    await p2.read(alertsProvider.notifier).add(_alert('new_o1'));
    await _settle();
    expect(account.docs['u1']!.keys, ['new_o1']);
    expect(_ids(p2), ['new_o1']);
  });

  test('السجل القديم المحفوظ على الجهاز فقط يُرفع للحساب مرة واحدة', () async {
    final account = _FakeAccount();
    final local = [jsonEncode(_alert('old').toMap())];
    final phone = await _phone(account, prefs: {'app_alerts_u1': local});
    await _settle();

    expect(account.docs['u1']!.keys, ['old']);
    expect(_ids(phone), ['old']);

    // بعد الرفع: حذفه من جهاز آخر لا يعيده هذا الجهاز.
    await account.delete('u1', ['old']);
    await _settle();
    expect(_ids(phone), isEmpty);
  });

  test('كل حساب يرى سجله وحده', () async {
    final account = _FakeAccount()..docs['u2'] = {'x': _alert('x')};
    final phone = await _phone(account);
    expect(_ids(phone), isEmpty);
  });
}
