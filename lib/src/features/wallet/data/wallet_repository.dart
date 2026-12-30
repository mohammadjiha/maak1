import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/wallet_account.dart';
import '../domain/wallet_transaction.dart';
import '../../../core/data/safe_read.dart';

abstract class WalletRepository {
  /// يتابع محفظة المستخدم لحظياً؛ يُصدر null إذا لم تُنشأ بعد.
  Stream<WalletAccount?> watch(String uid);

  Future<WalletAccount?> fetch(String uid);

  /// يطبّق عملية (إيداع/سحب): يعدّل الرصيد ويضيف العملية للسجل.
  /// في الإنتاج لا يُستدعى من التطبيق — الرصيد يعدّله المشرف فقط.
  Future<void> applyTransaction(String uid, WalletTransaction tx);

  /// هل تحتاج العمليات موافقة الإدارة؟ (في Firebase نعم، في وضع التطوير لا).
  bool get requiresApproval;

  /// يرسل طلب إيداع/سحب. في Firebase يُنشئ طلباً معلّقاً يراجعه المشرف؛
  /// في وضع التطوير يُطبَّق مباشرة.
  Future<void> requestTransaction(String uid, WalletTransaction tx);

  /// طلبات المستخدم المعلّقة (بانتظار مراجعة الإدارة).
  Stream<List<WalletRequest>> watchPendingRequests(String uid);

  /// يتابع سجل عمليات المحفظة، الأحدث أولاً.
  /// سجل العمليات، الأحدث أولاً. [limit] يحدّ الجلب من الخادم (تحميل تدريجي).
  Stream<List<WalletTransaction>> watchTransactions(String uid, {int? limit});
}

class FirestoreWalletRepository implements WalletRepository {
  FirestoreWalletRepository(this._firestore);

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      _firestore.collection('wallets').doc(uid);

  CollectionReference<Map<String, dynamic>> _txCol(String uid) =>
      _doc(uid).collection('transactions');

  @override
  Stream<WalletAccount?> watch(String uid) {
    return _doc(uid).snapshots().map(
          (snapshot) => snapshot.exists
              ? WalletAccount.fromMap(uid, snapshot.data()!)
              : null,
        );
  }

  @override
  Future<WalletAccount?> fetch(String uid) async {
    final snapshot = await _doc(uid).get();
    if (!snapshot.exists) return null;
    return WalletAccount.fromMap(uid, snapshot.data()!);
  }

  @override
  Future<void> applyTransaction(String uid, WalletTransaction tx) async {
    final walletRef = _doc(uid);
    final txRef = _txCol(uid).doc();
    await _firestore.runTransaction((t) async {
      final snap = await t.get(walletRef);
      final balance = ((snap.data()?['balance'] as num?) ?? 0).toDouble();
      if (tx.type == TxType.withdraw && balance < tx.amount) {
        throw Exception('الرصيد غير كافٍ لإتمام السحب.');
      }
      final delta = tx.signedAmount;
      t.set(
        walletRef,
        {'balance': balance + delta, 'lastTransactionAmount': delta},
        SetOptions(merge: true),
      );
      t.set(txRef, tx.toMap());
    });
  }

  @override
  Stream<List<WalletTransaction>> watchTransactions(String uid, {int? limit}) {
    Query<Map<String, dynamic>> q =
        _txCol(uid).orderBy('createdAt', descending: true);
    if (limit != null) q = q.limit(limit);
    return q.snapshots().map(
          (snapshot) => snapshot.docs
              .map((doc) => WalletTransaction.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  @override
  bool get requiresApproval => true;

  @override
  Future<void> requestTransaction(String uid, WalletTransaction tx) async {
    if (tx.type == TxType.withdraw) {
      final account = await fetch(uid);
      // طلبات السحب المعلّقة محجوزة من الرصيد: لا يُطلب سحب نفس المبلغ مرتين.
      final pending = await watchPendingRequests(uid).first;
      final held = pending
          .where((r) => r.type == TxType.withdraw)
          .fold<double>(0, (s, r) => s + r.amount);
      if ((account?.balance ?? 0) - held < tx.amount) {
        throw Exception(held > 0
            ? 'الرصيد المتاح غير كافٍ — جزء منه محجوز لطلب سحب سابق.'
            : 'الرصيد غير كافٍ لطلب هذا السحب.');
      }
    }
    await _firestore.collection('walletRequests').add({
      'uid': uid,
      'type': tx.type.id,
      'amount': tx.amount,
      'note': tx.note,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Stream<List<WalletRequest>> watchPendingRequests(String uid) {
    // استعلام بحقل واحد (بلا فهرس مركّب) ثم تصفية الحالة على الجهاز.
    return _firestore
        .collection('walletRequests')
        .where('uid', isEqualTo: uid)
        .snapshots()
        .map((s) => s.docs
            .map((d) => WalletRequest.fromMap(d.id, d.data()))
            .where((r) => r.status == 'pending')
            .toList());
  }
}

/// طلب إيداع/سحب بانتظار مراجعة الإدارة.
class WalletRequest {
  const WalletRequest({
    required this.id,
    required this.type,
    required this.amount,
    required this.status,
  });

  final String id;
  final TxType type;
  final double amount;
  final String status;

  factory WalletRequest.fromMap(String id, Map<String, dynamic> map) =>
      WalletRequest(
        id: id,
        type: TxType.fromId(readAs<String>(map['type'])),
        amount: readNum(map['amount'])?.toDouble() ?? 0,
        status: readAs<String>(map['status']) ?? 'pending',
      );
}

/// نسخة تطوير قابلة للتعديل في الذاكرة، لتشغيل الواجهة بدون Firebase.
class DevWalletRepository implements WalletRepository {
  final _accounts = <String, WalletAccount>{};
  final _controllers = <String, StreamController<WalletAccount?>>{};
  final _txs = <String, List<WalletTransaction>>{};
  final _txControllers = <String, StreamController<List<WalletTransaction>>>{};
  var _nextId = 1;

  WalletAccount _accountFor(String uid) =>
      _accounts.putIfAbsent(uid, () => _demo(uid));

  StreamController<WalletAccount?> _controllerFor(String uid) =>
      _controllers.putIfAbsent(
          uid, () => StreamController<WalletAccount?>.broadcast());

  List<WalletTransaction> _txFor(String uid) =>
      _txs.putIfAbsent(uid, () => <WalletTransaction>[]);

  StreamController<List<WalletTransaction>> _txControllerFor(String uid) =>
      _txControllers.putIfAbsent(
          uid, () => StreamController<List<WalletTransaction>>.broadcast());

  @override
  Stream<WalletAccount?> watch(String uid) async* {
    yield _accountFor(uid);
    yield* _controllerFor(uid).stream;
  }

  @override
  Future<WalletAccount?> fetch(String uid) async => _accountFor(uid);

  @override
  Future<void> applyTransaction(String uid, WalletTransaction tx) async {
    final account = _accountFor(uid);
    if (tx.type == TxType.withdraw && account.balance < tx.amount) {
      throw Exception('الرصيد غير كافٍ لإتمام السحب.');
    }
    final delta = tx.signedAmount;
    _accounts[uid] = account.copyWith(
      balance: account.balance + delta,
      lastTransactionAmount: delta,
    );
    _controllerFor(uid).add(_accounts[uid]);

    final list = _txFor(uid);
    list.insert(
        0,
        WalletTransaction(
          id: 't${_nextId++}',
          type: tx.type,
          amount: tx.amount,
          note: tx.note,
          createdAt: DateTime.now(),
        ));
    _txControllerFor(uid).add(List.unmodifiable(list));
  }

  @override
  Stream<List<WalletTransaction>> watchTransactions(String uid,
      {int? limit}) async* {
    List<WalletTransaction> cut(List<WalletTransaction> l) =>
        List.unmodifiable(limit == null ? l : l.take(limit));
    yield cut(_txFor(uid));
    yield* _txControllerFor(uid).stream.map(cut);
  }

  @override
  bool get requiresApproval => false;

  @override
  Future<void> requestTransaction(String uid, WalletTransaction tx) =>
      applyTransaction(uid, tx);

  @override
  Stream<List<WalletRequest>> watchPendingRequests(String uid) =>
      Stream.value(const <WalletRequest>[]);

  WalletAccount _demo(String uid) {
    final now = DateTime.now();
    return WalletAccount(
      publicId: '4421-8890',
      balance: 4500,
      pendingBalance: 1200,
      lastTransactionAmount: 250,
      subscription: Subscription(
        planName: 'باقة المحطة المتقدمة',
        monthlyPrice: 299,
        expiresAt: now.add(const Duration(days: 5)),
        autoRenew: true,
      ),
      dues: Dues(
        currentDebt: 150,
        suspensionLimit: 250,
        nextSettlementAt: now.add(const Duration(days: 10)),
      ),
      paymentMethods: const [
        SavedPaymentMethod(
          id: '0',
          title: 'تحويل بنكي إسلامي',
          subtitle: 'البنك الإسلامي الأردني - ****4421',
          kind: PaymentMethodKind.bank,
          isDefault: true,
        ),
        SavedPaymentMethod(
          id: '1',
          title: 'بطاقة ائتمانية',
          subtitle: 'فيزا - ****8890',
          kind: PaymentMethodKind.card,
        ),
      ],
    );
  }
}
