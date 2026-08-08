import 'package:cloud_firestore/cloud_firestore.dart' hide Order;

import '../../orders/domain/order.dart';
import '../../stations/domain/station.dart';

/// وصول المشرف العام (الأدمن) لبيانات كل المنصّة.
class AdminRepository {
  AdminRepository(this._firestore);

  final FirebaseFirestore _firestore;

  /// هل هذا المستخدم مشرف؟ (وجود وثيقة admins/{uid}).
  Future<bool> isAdmin(String uid) async {
    final doc = await _firestore.collection('admins').doc(uid).get();
    return doc.exists;
  }

  /// كل المحطات، متابَعة لحظياً.
  Stream<List<Station>> watchStations() {
    return _firestore.collection('stations').snapshots().map(
          (snapshot) => snapshot.docs
              .map((doc) => Station.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  /// أحدث الطلبات على مستوى المنصّة (ترتيب بحقل createdAt فقط، بلا فهرس مركّب).
  Stream<List<Order>> watchRecentOrders({int limit = 300}) {
    return _firestore
        .collection('orders')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => Order.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  /// عدد المستخدمين المسجّلين.
  Future<int> usersCount() async {
    final agg = await _firestore.collection('users').count().get();
    return agg.count ?? 0;
  }

  /// اعتماد محطة (قبول طلب انضمامها).
  Future<void> approveStation(String stationId) =>
      updateStation(stationId, {'isVerified': true});

  /// تحديث حقول محطة (توثيق/حظر/تفعيل) — للإدارة.
  Future<void> updateStation(String stationId, Map<String, dynamic> data) {
    return _firestore
        .collection('stations')
        .doc(stationId)
        .set(data, SetOptions(merge: true));
  }

  /// يقرأ بيانات مالك المحطة (اسم/بريد/هاتف) من users.
  Future<Map<String, dynamic>?> getUser(String uid) async {
    if (uid.isEmpty) return null;
    final doc = await _firestore.collection('users').doc(uid).get();
    return doc.exists ? doc.data() : null;
  }
}
