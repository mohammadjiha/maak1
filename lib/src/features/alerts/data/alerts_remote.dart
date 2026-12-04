import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/app_alert.dart';

/// سجل التنبيهات على الحساب نفسه (users/{uid}/alerts/{id})، لا على الجهاز:
/// من يغيّر تلفونه ويدخل بنفس الحساب يجد إشعاراته السابقة كما هي.
///
/// معرّف الوثيقة هو [AppAlert.id] (مشتق من الطلب والحدث)، فلو سجّل جهازان
/// للحساب نفسه الحدث ذاته تبقى نسخة واحدة.
abstract interface class AlertsRemote {
  /// أحدث [limit] تنبيه للمستخدم، مرتبة من الأحدث، وتتحدّث لحظياً.
  Stream<List<AppAlert>> watch(String uid, {int limit});

  Future<void> upsert(String uid, Iterable<AppAlert> alerts);

  Future<void> delete(String uid, Iterable<String> ids);

  Future<void> markRead(String uid, Iterable<String> ids);

  /// يمسح سجل الحساب كله (زر «مسح الكل» وحذف الحساب).
  Future<void> clear(String uid);
}

class FirestoreAlertsRemote implements AlertsRemote {
  FirestoreAlertsRemote(this._db);

  final FirebaseFirestore _db;

  /// حدّ الكتابات في دفعة Firestore الواحدة.
  static const _batchLimit = 450;

  CollectionReference<Map<String, dynamic>> _col(String uid) =>
      _db.collection('users').doc(uid).collection('alerts');

  @override
  Stream<List<AppAlert>> watch(String uid, {int limit = 200}) => _col(uid)
      .orderBy('at', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => [for (final d in s.docs) _fromDoc(d)]);

  /// [at] وقت مطلق، فيظهر الوقت صحيحاً حتى لو اختلفت منطقة الجهاز الجديد.
  static AppAlert _fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final data = d.data();
    final at = data['at'];
    return AppAlert.fromMap({
      ...data,
      'id': d.id,
      if (at is Timestamp) 'createdAt': at.toDate().toIso8601String(),
    });
  }

  @override
  Future<void> upsert(String uid, Iterable<AppAlert> alerts) =>
      _inBatches(alerts.where((a) => a.id.isNotEmpty), (b, a) {
        b.set(_col(uid).doc(a.id), {
          ...a.toMap()..remove('id'),
          // للترتيب في الاستعلام: createdAt نص محلي، و[at] وقت مطلق.
          'at': Timestamp.fromDate(a.createdAt),
        });
      });

  @override
  Future<void> delete(String uid, Iterable<String> ids) => _inBatches(
    ids.where((id) => id.isNotEmpty),
    (b, id) => b.delete(_col(uid).doc(id)),
  );

  @override
  Future<void> markRead(String uid, Iterable<String> ids) => _inBatches(
    ids.where((id) => id.isNotEmpty),
    (b, id) => b.update(_col(uid).doc(id), {'read': true}),
  );

  @override
  Future<void> clear(String uid) async {
    while (true) {
      final page = await _col(uid).limit(_batchLimit).get();
      if (page.docs.isEmpty) return;
      await _inBatches(page.docs, (b, d) => b.delete(d.reference));
    }
  }

  Future<void> _inBatches<T>(
    Iterable<T> items,
    void Function(WriteBatch batch, T item) write,
  ) async {
    final list = items.toList();
    for (var i = 0; i < list.length; i += _batchLimit) {
      final batch = _db.batch();
      for (final item in list.skip(i).take(_batchLimit)) {
        write(batch, item);
      }
      await batch.commit();
    }
  }
}
