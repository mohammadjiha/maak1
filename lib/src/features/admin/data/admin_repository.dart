import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../auth/data/phone_index_repository.dart';
import '../../orders/domain/order.dart';
import '../../support/data/ticket_repository.dart';
import '../../support/domain/ticket.dart';
import '../../stations/domain/station.dart';
import '../domain/admin_doc.dart';

/// وصول المشرف العام (السوبر أدمن) لبيانات المنصّة كاملة.
///
/// الصلاحية الفعلية تُفرض في قواعد Firestore (وجود admins/{uid})، فكل ما هنا
/// يفشل تلقائياً لأي حساب ليس مشرفاً حتى لو وصل لهذه الشاشات.
class AdminRepository {
  AdminRepository(this._db);

  final FirebaseFirestore _db;

  // ـــــــــ الصلاحية ـــــــــ

  /// هل هذا المستخدم مشرف؟ (وجود وثيقة admins/{uid}).
  Future<bool> isAdmin(String uid) async {
    final doc = await _db.collection('admins').doc(uid).get();
    return doc.exists;
  }

  // ـــــــــ القراءة ـــــــــ

  Stream<List<Station>> watchStations() =>
      _db.collection('stations').snapshots().map((s) =>
          s.docs.map((d) => Station.fromMap(d.id, d.data())).toList());

  /// المحطات كوثائق خام (لحقول التوثيق: السجل التجاري، الآيبان، الملاحظات...).
  Stream<Map<String, AdminDoc>> watchStationDocs() =>
      _db.collection('stations').snapshots().map((s) => {
            for (final d in s.docs) d.id: AdminDoc(d.id, d.data()),
          });

  /// أحدث الطلبات على مستوى المنصّة (ترتيب بحقل createdAt فقط، بلا فهرس مركّب).
  Stream<List<Order>> watchRecentOrders({int limit = 300}) => _db
      .collection('orders')
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => s.docs.map((d) => Order.fromMap(d.id, d.data())).toList());

  /// طلبات عميل معيّن (فلتر مساواة واحد فلا يحتاج فهرساً مركّباً).
  Stream<List<Order>> watchCustomerOrders(String uid) => _db
      .collection('orders')
      .where('customerId', isEqualTo: uid)
      .limit(100)
      .snapshots()
      .map(_sortOrders);

  /// طلبات محطة معيّنة.
  Stream<List<Order>> watchStationOrders(String stationId) => _db
      .collection('orders')
      .where('stationId', isEqualTo: stationId)
      .limit(300)
      .snapshots()
      .map(_sortOrders);

  Stream<Order?> watchOrder(String id) =>
      _db.collection('orders').doc(id).snapshots().map(
          (d) => d.exists ? Order.fromMap(d.id, d.data()!) : null);

  List<Order> _sortOrders(QuerySnapshot<Map<String, dynamic>> s) {
    final list = s.docs.map((d) => Order.fromMap(d.id, d.data())).toList();
    list.sort((a, b) =>
        (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
    return list;
  }

  /// مجموعة كاملة كوثائق عامة.
  Stream<List<AdminDoc>> watchCollection(String path) => _db
      .collection(path)
      .snapshots()
      .map((s) => s.docs.map(AdminDoc.fromSnapshot).toList());

  /// كل التقييمات عبر كل المحطات (collectionGroup).
  Stream<List<AdminDoc>> watchAllReviews() => _db
      .collectionGroup('reviews')
      .snapshots()
      .map((s) => s.docs.map(AdminDoc.fromSnapshot).toList());

  Stream<AdminDoc?> watchDoc(String path) => _db.doc(path).snapshots().map(
      (d) => d.exists ? AdminDoc(d.id, d.data() ?? const {}) : null);

  Stream<List<AdminDoc>> watchTicketMessages(String ticketId) => _db
      .collection('tickets')
      .doc(ticketId)
      .collection('messages')
      .orderBy('createdAt')
      .snapshots()
      .map((s) => s.docs.map(AdminDoc.fromSnapshot).toList());

  /// رسائل أي محادثة (طلب، أو محادثة عامة بين عميل ومحطة) بترتيب زمني.
  Stream<List<AdminDoc>> watchMessages(String path) => _db
      .collection(path)
      .orderBy('createdAt')
      .snapshots()
      .map((s) => s.docs.map(AdminDoc.fromSnapshot).toList());

  /// كل المحادثات العامة بين العملاء والمحطات (collectionGroup).
  Stream<List<AdminDoc>> watchAllStationChats() => _db
      .collectionGroup('customerChats')
      .snapshots()
      .map((s) => s.docs.map(AdminDoc.fromSnapshot).toList());

  /// آخر عمليات محفظة مستخدم.
  Stream<List<AdminDoc>> watchWalletTransactions(String uid,
          {int limit = 30}) =>
      _db
          .collection('wallets')
          .doc(uid)
          .collection('transactions')
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .snapshots()
          .map((s) => s.docs.map(AdminDoc.fromSnapshot).toList());

  Future<List<AdminDoc>> fetchSub(String path, {int limit = 20}) async {
    final s = await _db.collection(path).limit(limit).get();
    return s.docs.map(AdminDoc.fromSnapshot).toList();
  }

  Future<int> usersCount() async {
    final agg = await _db.collection('users').count().get();
    return agg.count ?? 0;
  }

  // ـــــــــ الكتابة ـــــــــ

  /// تحديث أي وثيقة بالدمج (المحطات، المستخدمون، التذاكر، الباقات...).
  Future<void> merge(String path, Map<String, dynamic> data) =>
      _db.doc(path).set(data, SetOptions(merge: true));

  /// مثل [merge] لكن لا يُنشئ الوثيقة إن لم تكن موجودة.
  Future<void> updateIfExists(String path, Map<String, dynamic> data) async {
    final ref = _db.doc(path);
    if ((await ref.get()).exists) await ref.update(data);
  }

  Future<void> add(String collection, Map<String, dynamic> data) =>
      _db.collection(collection).add(data);

  Future<void> delete(String path) => _db.doc(path).delete();

  /// حذف نهائي لعدة وثائق بدفعات (حد Firestore 500 عملية للدفعة الواحدة).
  Future<void> deleteMany(Iterable<String> paths) async {
    final list = paths.toList();
    for (var i = 0; i < list.length; i += 450) {
      final batch = _db.batch();
      for (final p in list.skip(i).take(450)) {
        batch.delete(_db.doc(p));
      }
      await batch.commit();
    }
  }

  /// حذف محطات نهائياً مع منتجاتها وتقييماتها (حتى لا تبقى بيانات يتيمة
  /// تظهر في لوحة التقييمات).
  Future<void> deleteStations(Iterable<String> stationIds) async {
    final paths = <String>[];
    for (final id in stationIds) {
      final station = _db.collection('stations').doc(id);
      final products = await station.collection('products').get();
      final reviews = await station.collection('reviews').get();
      paths
        ..addAll(products.docs.map((d) => d.reference.path))
        ..addAll(reviews.docs.map((d) => d.reference.path))
        ..add(station.path);
    }
    await deleteMany(paths);
  }

  /// موافقة على طلب إيداع/سحب: تُطبَّق ذرّياً على المحفظة وسجل عملياتها
  /// (نفس منطق لوحة الويب).
  Future<void> approveWalletRequest(String requestId) async {
    final reqRef = _db.collection('walletRequests').doc(requestId);
    await _db.runTransaction((t) async {
      final req = await t.get(reqRef);
      final r = req.data();
      if (r == null || r['status'] != 'pending') {
        throw Exception('الطلب لم يعد معلّقاً');
      }
      final uid = r['uid'] as String? ?? '';
      final walletRef = _db.collection('wallets').doc(uid);
      final wallet = await t.get(walletRef);
      if (!wallet.exists) throw Exception('المستخدم ليس لديه محفظة');

      final amount = (r['amount'] as num?)?.toDouble() ?? 0;
      final balance = (wallet.data()?['balance'] as num?)?.toDouble() ?? 0;
      final isWithdraw = r['type'] == 'withdraw';
      final delta = isWithdraw ? -amount : amount;
      if (balance + delta < 0) throw Exception('الرصيد غير كافٍ للسحب');

      t.update(walletRef, {
        'balance': balance + delta,
        'lastTransactionAmount': delta,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      t.set(walletRef.collection('transactions').doc(), {
        'type': r['type'],
        'amount': amount,
        'note': (r['note'] as String?)?.isNotEmpty == true
            ? r['note']
            : 'بموافقة الإدارة',
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      });
      t.update(reqRef, {
        'status': 'approved',
        'processedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// تعديل رصيد محفظة يدوياً من الإدارة (إضافة أو خصم) مع قيد في سجل
  /// العمليات، ذرّياً. تُنشأ المحفظة إن لم تكن موجودة.
  Future<void> adjustWallet(String uid, double delta, String note) async {
    if (delta == 0) return;
    final walletRef = _db.collection('wallets').doc(uid);
    await _db.runTransaction((t) async {
      final wallet = await t.get(walletRef);
      final balance = (wallet.data()?['balance'] as num?)?.toDouble() ?? 0;
      if (balance + delta < 0) throw Exception('الرصيد ما بيكفي للخصم');
      final data = {
        'balance': balance + delta,
        'lastTransactionAmount': delta,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (wallet.exists) {
        t.update(walletRef, data);
      } else {
        t.set(walletRef, {
          'publicId': uid,
          'pendingBalance': 0,
          'dues': {'currentDebt': 0, 'suspensionLimit': 0},
          ...data,
        });
      }
      t.set(walletRef.collection('transactions').doc(), {
        'type': delta > 0 ? 'deposit' : 'withdraw',
        'amount': delta.abs(),
        'note': note.isEmpty ? 'تعديل من الإدارة' : note,
        'byAdmin': true,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      });
    });
  }

  /// ضبط مديونية المحفظة (مستحقات المحطة للمنصّة) على قيمة محددة.
  Future<void> setWalletDebt(String uid, double debt) =>
      _db.collection('wallets').doc(uid).set({
        'dues': {'currentDebt': debt},
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

  /// فكّ ارتباط رقم جوال بحسابه في فهرس الأرقام، ليقدر يسجّل فيه من جديد.
  /// يعيد false إن لم يكن الرقم مسجّلاً لهذا الحساب.
  Future<bool> releasePhone(String phoneE164, String uid) async {
    final ref = _db.collection('phone_index').doc(phoneFingerprint(phoneE164));
    final doc = await ref.get();
    if (!doc.exists || doc.data()?['uid'] != uid) return false;
    await ref.delete();
    return true;
  }

  /// رد الدعم الفني على تذكرة: نفس مسار رسائل العميل (فتظهر عنده فوراً)،
  /// وتصبح «بانتظار ردك» مع علامة «رد جديد» عند صاحبها.
  Future<void> replyTicket(String ticketId, String body) {
    final me = FirebaseAuth.instance.currentUser;
    return TicketRepository(_db).addMessage(
      ticketId,
      TicketMessage(
        senderId: me?.uid ?? '',
        senderName: kSupportSenderName,
        body: body,
        role: TicketRole.support,
      ),
    );
  }

  /// المشرف فتح المحادثة: تختفي «بانتظار ردّك» حتى يكتب العميل من جديد.
  Future<void> markTicketRead(String ticketId) =>
      TicketRepository(_db).markReadBySupport(ticketId);

  /// يبعت رسالة إعادة التعيين من Firebase على بريد المستخدم، بالعربي.
  Future<void> sendPasswordReset(String email) async {
    await FirebaseAuth.instance.setLanguageCode('ar');
    await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
  }

  /// حالة حساب الدخول من Firebase Authentication: بريده الفعلي، وهل إله
  /// كلمة مرور أصلاً (حساب الجوال بيدخل برمز ما بكلمة مرور).
  Future<AuthLoginStatus> loginStatus(String uid) async {
    final data = await _passwordAction(uid, 'status');
    return AuthLoginStatus(
      email: data['email'] as String? ?? '',
      hasPassword: data['hasPassword'] as bool? ?? false,
    );
  }

  /// رابط إعادة تعيين حقيقي يولّده الخادم، يبعته المشرف للمستخدم بنفسه.
  Future<String> passwordResetLink(String uid) async =>
      (await _passwordAction(uid, 'link'))['link'] as String? ?? '';

  /// يعيّن كلمة مرور جديدة للمستخدم مباشرة (6 أحرف على الأقل).
  Future<void> setPassword(String uid, String password) =>
      _passwordAction(uid, 'set', password);

  Future<Map<String, dynamic>> _passwordAction(String uid, String action,
      [String? password]) async {
    try {
      final result = await FirebaseFunctions.instance
          .httpsCallable('adminPasswordAction')
          .call<Object?>({
        'uid': uid,
        'action': action,
        'password': ?password,
      });
      return Map<String, dynamic>.from(result.data as Map? ?? const {});
    } on FirebaseFunctionsException catch (e) {
      // رسائل الدالة نفسها بالعربي؛ غيرها غالباً يعني إن الدالة مش مرفوعة.
      final message = e.message ?? '';
      if (RegExp(r'[\u0600-\u06FF]').hasMatch(message)) {
        throw Exception(message);
      }
      throw Exception(
          'تعذّر الوصول لدالة كلمة المرور. تأكد إنها مرفوعة (firebase deploy --only functions).');
    }
  }

  static Object get serverTime => FieldValue.serverTimestamp();
}

/// حالة دخول مستخدم بكلمة المرور كما يراها Firebase Authentication.
class AuthLoginStatus {
  const AuthLoginStatus({required this.email, required this.hasPassword});
  final String email;
  final bool hasPassword;
}
