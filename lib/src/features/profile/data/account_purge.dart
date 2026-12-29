import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

/// حالات الطلب التي انتهت (لا ينتظرها أحد).
const _closedStatuses = {'delivered', 'cancelled'};

/// ما يُكتب في الطلب المنتهي عند حذف حساب العميل: يبقى المبلغ والأصناف
/// والتاريخ والمحطة للحسابات، ويُمسح كل ما يدل على الشخص.
const customerOrderRedaction = <String, Object?>{
  'customerName': '',
  'addressPhone': '',
  'addressSummary': '',
  'addressLandmark': '',
  'addressLabel': '',
  'note': '',
  'location': null,
  'driverLocation': null,
  'customerDeleted': true,
};

/// ما يُكتب في طلبات المحطة المنتهية عند حذف حساب صاحبها.
const stationOrderRedaction = <String, Object?>{
  'driverName': '',
  'driverPhone': '',
  'driverImageUrl': '',
  'driverLocation': null,
  'stationDeleted': true,
};

/// وثيقة المحطة بعد حذف حساب صاحبها: تبقى (الطلبات والعمولات والتسويات
/// مربوطة بمعرّفها) لكن مقفلة ومخفية وبلا تواصل أو صور أو عنوان تفصيلي.
Map<String, Object?> stationRedaction() => {
      'deleted': true,
      'deletedAt': FieldValue.serverTimestamp(),
      'isOpen': false,
      'phone': '',
      'address': '',
      'description': '',
      'imageUrl': '',
      'logoUrl': '',
      'location': null,
    };

/// سبب يمنع حذف الحساب الآن، يُعرض للمستخدم كما هو.
class DeletionBlocked implements Exception {
  const DeletionBlocked(this.message);
  final String message;
  @override
  String toString() => message;
}

/// الحذف النهائي لحساب: نفس الخطوات من التطبيق (صاحب الحساب) ومن لوحة
/// المشرف، وتطابق `hosting/account/purge.js` (صفحة الحذف على الويب ولوحة
/// الويب). القواعد تسمح بكل خطوة فقط بعد كتابة شاهد الحذف
/// (deletedAccounts/{uid})، فالحذف المنقطع يُكمَل لاحقاً من حيث وقف.
///
/// يُحذف: الملف الشخصي والعناوين والتنبيهات وطرق الدفع المحفوظة والمحادثات
/// وتذاكر الدعم والصور ومنتجات المحطة ووثائق توثيقها.
/// يبقى بلا بيانات شخصية: الطلبات المنتهية (المبالغ والتواريخ)، التقييمات
/// (الرقم فقط)، وثيقة المحطة (مقفلة)، المحفظة وطلبات الإيداع والسحب
/// والتسويات والاشتراكات.
class AccountPurge {
  AccountPurge(this._db, this._storage);

  final FirebaseFirestore _db;
  final FirebaseStorage? _storage;

  DocumentReference<Map<String, dynamic>> tombstone(String uid) =>
      _db.collection('deletedAccounts').doc(uid);

  /// هل بدأ حذف هذا الحساب (من صاحبه أو من المشرف)؟
  Future<bool> isDeleted(String uid) async =>
      (await tombstone(uid).get(const GetOptions(source: Source.server)))
          .exists;

  /// طلبات لم تنتهِ بعد على الحساب: العميل ينتظرها أو المحطة تعمل عليها.
  /// لا يُحذف الحساب وعليه طلب مفتوح، حتى لا يضيع حق أحد الطرفين.
  Future<void> ensureNoOpenOrders(String uid, {String? stationId}) async {
    final mine = await _db
        .collection('orders')
        .where('customerId', isEqualTo: uid)
        .get();
    if (mine.docs.any((d) => !_closedStatuses.contains(d.data()['status']))) {
      throw const DeletionBlocked(
          'عندك طلب لسا ما خلص. استلمه أو ألغِه، وبعدها احذف حسابك.');
    }
    if (stationId == null) return;
    final station = await _db
        .collection('orders')
        .where('stationId', isEqualTo: stationId)
        .get();
    if (station.docs
        .any((d) => !_closedStatuses.contains(d.data()['status']))) {
      throw const DeletionBlocked(
          'في طلبات مفتوحة على محطتك. سلّمها أو ألغِها، وبعدها احذف حسابك.');
    }
  }

  /// عمولة المنصّة غير المسدّدة على المحطة: نفس حساب لوحة المشرف
  /// (المبيعات الموصّلة × النسبة − التسويات المحصّلة).
  Future<double> unpaidCommission(String ownerId, String stationId) async {
    final station = await _db.collection('stations').doc(stationId).get();
    final orders = await _db
        .collection('orders')
        .where('stationId', isEqualTo: stationId)
        .get();
    final sales = orders.docs
        .where((d) => d.data()['status'] == 'delivered')
        .fold<double>(0, (s, d) => s + ((d.data()['total'] as num?) ?? 0));
    final own = station.data()?['commissionRate'];
    var rate = 0.10;
    if (own is num && own > 0) {
      rate = own.toDouble();
    } else {
      final platform = await _db.collection('config').doc('platform').get();
      final pct = platform.data()?['commissionRate'];
      if (pct is num && pct > 0) rate = pct.toDouble() / 100;
    }
    final settlements = await _db
        .collection('settlements')
        .where('ownerId', isEqualTo: ownerId)
        .get();
    final collected = settlements.docs
        .fold<double>(0, (s, d) => s + ((d.data()['amount'] as num?) ?? 0));
    final debt = sales * rate - collected;
    return debt > 0 ? debt : 0;
  }

  Future<void> ensureNoUnpaidCommission(String ownerId, String stationId) async {
    final debt = await unpaidCommission(ownerId, stationId);
    if (debt > 0.01) {
      throw DeletionBlocked(
          'على محطتك عمولة غير مسدّدة (${debt.toStringAsFixed(2)} د.أ). '
          'سدّدها للإدارة، وبعدها احذف حسابك.');
    }
  }

  /// يكتب شاهد الحذف (أول خطوة، وبعدها لا رجعة).
  Future<void> markDeleted(
    String uid, {
    required bool byAdmin,
    required String accountType,
    String? stationId,
  }) async {
    final ref = tombstone(uid);
    if ((await ref.get(const GetOptions(source: Source.server))).exists) {
      return;
    }
    await ref.set({
      'by': byAdmin ? 'admin' : 'self',
      'accountType': accountType,
      'stationId': ?stationId,
      'requestedAt': FieldValue.serverTimestamp(),
    });
  }

  /// يمسح بيانات الحساب. آمن للتكرار: كل خطوة تتخطى ما مُسح سابقاً.
  Future<void> purge(String uid, {String? stationId}) async {
    final stations = await _db.collection('stations').get();
    stationId ??= stations.docs
        .where((d) => d.data()['ownerId'] == uid)
        .map((d) => d.id)
        .firstOrNull;

    // 1) الطلبات: المنتهية تبقى سجلاً مالياً بلا بيانات الشخص، ومحادثاتها تُمسح.
    final orders = await _db
        .collection('orders')
        .where('customerId', isEqualTo: uid)
        .get();
    for (final o in orders.docs) {
      await _deleteAll(o.reference.collection('messages'));
      if (o.data()['customerDeleted'] != true &&
          _closedStatuses.contains(o.data()['status'])) {
        await o.reference.update(customerOrderRedaction);
      }
    }

    // 2) عبر كل المحطات: محادثة العميل العامة معها، وتقييماته لها.
    for (final s in stations.docs) {
      final chat = s.reference.collection('customerChats').doc(uid);
      if ((await chat.get()).exists) {
        await _deleteAll(chat.collection('messages'));
        await chat.delete();
      }
      final reviews = await s.reference
          .collection('reviews')
          .where('authorId', isEqualTo: uid)
          .get();
      for (final r in reviews.docs) {
        if (r.data()['authorDeleted'] == true) continue;
        await r.reference.update({
          'authorName': '',
          'authorPhotoUrl': '',
          'comment': '',
          'authorDeleted': true,
        });
      }
    }

    // 3) تذاكر الدعم التي فتحها.
    final tickets = await _db
        .collection('tickets')
        .where('customerId', isEqualTo: uid)
        .get();
    for (final t in tickets.docs) {
      await _deleteAll(t.reference.collection('messages'));
      await t.reference.delete();
    }

    // 4) المحطة: تبقى للحسابات، وتُمسح منتجاتها ومحادثاتها ووثائقها.
    if (stationId != null) await _purgeStation(stationId);

    // 5) الصور المرفوعة.
    await _deleteFolder('users/$uid/avatar');
    await _deleteFolder('stations/$uid/kyc');
    await _deleteFolder('stations/$uid');
    await _deleteFolder('products/$uid');

    // 6) الملف الشخصي وما تحته، آخراً (القواعد تقرأه في خطوات سابقة).
    final user = _db.collection('users').doc(uid);
    await _deleteAll(user.collection('addresses'));
    await _deleteAll(user.collection('alerts'));
    await _deleteAll(user.collection('paymentMethods'));
    if ((await user.get()).exists) await user.delete();

    await tombstone(uid).update({'purgedAt': FieldValue.serverTimestamp()});
  }

  Future<void> _purgeStation(String stationId) async {
    final station = _db.collection('stations').doc(stationId);
    final snap = await station.get();
    if (!snap.exists) return;

    final orders = await _db
        .collection('orders')
        .where('stationId', isEqualTo: stationId)
        .get();
    for (final o in orders.docs) {
      await _deleteAll(o.reference.collection('messages'));
      if (o.data()['stationDeleted'] != true &&
          _closedStatuses.contains(o.data()['status'])) {
        await o.reference.update(stationOrderRedaction);
      }
    }

    final chats = await station.collection('customerChats').get();
    for (final c in chats.docs) {
      await _deleteAll(c.reference.collection('messages'));
      await c.reference.delete();
    }
    await _deleteAll(station.collection('products'));
    await _deleteAll(station.collection('private'));
    if (snap.data()?['deleted'] != true) {
      await station.update(stationRedaction());
    }
  }

  Future<void> _deleteAll(Query<Map<String, dynamic>> query) async {
    while (true) {
      final page = await query.limit(300).get();
      if (page.docs.isEmpty) return;
      final batch = _db.batch();
      for (final d in page.docs) {
        batch.delete(d.reference);
      }
      await batch.commit();
      if (page.docs.length < 300) return;
    }
  }

  Future<void> _deleteFolder(String path) async {
    final storage = _storage;
    if (storage == null) return;
    try {
      final list = await storage.ref(path).listAll();
      for (final item in list.items) {
        await item.delete();
      }
    } on FirebaseException catch (e) {
      // مجلّد غير موجود أو بلا صلاحية سرد: لا شيء يُمسح.
      if (e.code != 'object-not-found' && e.code != 'unauthorized') rethrow;
    }
  }
}
