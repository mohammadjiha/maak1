import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/payment_method_entry.dart';

abstract class PaymentRepository {
  Stream<List<PaymentMethodEntry>> watch(String uid);
  Future<void> add(String uid, PaymentMethodEntry entry);
  Future<void> delete(String uid, String id);
  Future<void> setDefault(String uid, String id);
}

class FirestorePaymentRepository implements PaymentRepository {
  FirestorePaymentRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _col(String uid) =>
      _firestore.collection('users').doc(uid).collection('paymentMethods');

  @override
  Stream<List<PaymentMethodEntry>> watch(String uid) {
    return _col(uid).snapshots().map(
          (snapshot) => snapshot.docs
              .map((doc) => PaymentMethodEntry.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  @override
  Future<void> add(String uid, PaymentMethodEntry entry) async {
    await _col(uid).add(entry.toMap());
  }

  @override
  Future<void> delete(String uid, String id) => _col(uid).doc(id).delete();

  @override
  Future<void> setDefault(String uid, String id) async {
    final all = await _col(uid).get();
    final batch = _firestore.batch();
    for (final doc in all.docs) {
      batch.update(doc.reference, {'isDefault': doc.id == id});
    }
    await batch.commit();
  }
}

/// نسخة في الذاكرة لتشغيل الواجهة بدون Firebase.
class DevPaymentRepository implements PaymentRepository {
  final _byUser = <String, List<PaymentMethodEntry>>{};
  final _controllers = <String, StreamController<List<PaymentMethodEntry>>>{};
  var _nextId = 1;

  StreamController<List<PaymentMethodEntry>> _controllerFor(String uid) =>
      _controllers.putIfAbsent(
        uid,
        () => StreamController<List<PaymentMethodEntry>>.broadcast(),
      );

  List<PaymentMethodEntry> _listFor(String uid) =>
      _byUser.putIfAbsent(uid, () => <PaymentMethodEntry>[]);

  void _emit(String uid) =>
      _controllerFor(uid).add(List.unmodifiable(_listFor(uid)));

  @override
  Stream<List<PaymentMethodEntry>> watch(String uid) async* {
    yield List.unmodifiable(_listFor(uid));
    yield* _controllerFor(uid).stream;
  }

  @override
  Future<void> add(String uid, PaymentMethodEntry entry) async {
    final list = _listFor(uid);
    list.add(PaymentMethodEntry(
      id: 'pm${_nextId++}',
      kind: entry.kind,
      title: entry.title,
      details: entry.details,
      isDefault: entry.isDefault || list.isEmpty,
    ));
    _emit(uid);
  }

  @override
  Future<void> delete(String uid, String id) async {
    _listFor(uid).removeWhere((e) => e.id == id);
    _emit(uid);
  }

  @override
  Future<void> setDefault(String uid, String id) async {
    final list = _listFor(uid);
    for (var i = 0; i < list.length; i++) {
      final e = list[i];
      list[i] = PaymentMethodEntry(
        id: e.id,
        kind: e.kind,
        title: e.title,
        details: e.details,
        isDefault: e.id == id,
      );
    }
    _emit(uid);
  }
}
