import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/address.dart';

abstract class AddressRepository {
  Stream<List<Address>> watch(String uid);

  Future<String> add(String uid, Address address);

  Future<void> update(String uid, Address address);

  Future<void> remove(String uid, String addressId);

  /// يجعل عنواناً واحداً افتراضياً ويلغي الصفة عن البقية.
  Future<void> setDefault(String uid, String addressId);
}

class FirestoreAddressRepository implements AddressRepository {
  FirestoreAddressRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _collection(String uid) =>
      _firestore.collection('users').doc(uid).collection('addresses');

  @override
  Stream<List<Address>> watch(String uid) {
    return _collection(uid).snapshots().map(
          (snapshot) => snapshot.docs
              .map((doc) => Address.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  @override
  Future<String> add(String uid, Address address) async {
    final doc = _collection(uid).doc();
    await _write(doc, address.toMap());
    if (address.isDefault) await setDefault(uid, doc.id);
    return doc.id;
  }

  @override
  Future<void> update(String uid, Address address) async {
    await _write(_collection(uid).doc(address.id), address.toMap());
  }

  /// يكتب العنوان ثم يتأكّد من وصوله للخادم. مع الكاش المحلي قد تكتمل الكتابة
  /// على الجهاز فيظهر «تم الحفظ» ثم يرفضها الخادم أو لا تصله، فيختفي العنوان
  /// عند فتح الصفحة لاحقاً بلا أي رسالة.
  Future<void> _write(
    DocumentReference<Map<String, dynamic>> doc,
    Map<String, dynamic> data,
  ) async {
    try {
      await doc.set(data).timeout(const Duration(seconds: 15));
      await _firestore
          .waitForPendingWrites()
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw Exception(
        'تعذّر حفظ العنوان على الخادم. تحقّق من اتصالك وأعد المحاولة.',
      );
    }
    final saved = await doc.get(const GetOptions(source: Source.server));
    if (!saved.exists) {
      throw Exception('لم يُحفظ العنوان على الخادم، أعد المحاولة.');
    }
  }

  @override
  Future<void> remove(String uid, String addressId) async {
    await _collection(uid).doc(addressId).delete();
  }

  @override
  Future<void> setDefault(String uid, String addressId) async {
    // دفعة واحدة حتى لا يبقى عنوانان افتراضيَّين إن فشل جزء من العملية.
    final snapshot = await _collection(uid).get();
    final batch = _firestore.batch();
    for (final doc in snapshot.docs) {
      batch.update(doc.reference, {'isDefault': doc.id == addressId});
    }
    await batch.commit();
  }
}

/// نسخة في الذاكرة لتشغيل الواجهة بدون Firebase.
class DevAddressRepository implements AddressRepository {
  final _addresses = <Address>[];
  final _controller = StreamController<List<Address>>.broadcast();
  var _nextId = 1;

  void _emit() => _controller.add(List.unmodifiable(_addresses));

  @override
  Stream<List<Address>> watch(String uid) async* {
    yield List.unmodifiable(_addresses);
    yield* _controller.stream;
  }

  @override
  Future<String> add(String uid, Address address) async {
    final id = 'a${_nextId++}';
    _addresses.add(Address.fromMap(id, address.toMap()));
    if (address.isDefault) await setDefault(uid, id);
    _emit();
    return id;
  }

  @override
  Future<void> update(String uid, Address address) async {
    final index = _addresses.indexWhere((a) => a.id == address.id);
    if (index != -1) _addresses[index] = address;
    _emit();
  }

  @override
  Future<void> remove(String uid, String addressId) async {
    _addresses.removeWhere((a) => a.id == addressId);
    _emit();
  }

  @override
  Future<void> setDefault(String uid, String addressId) async {
    for (var i = 0; i < _addresses.length; i++) {
      _addresses[i] = _addresses[i].copyWith(
        isDefault: _addresses[i].id == addressId,
      );
    }
    _emit();
  }
}
