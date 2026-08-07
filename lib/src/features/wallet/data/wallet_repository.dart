import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/wallet_account.dart';

abstract class WalletRepository {
  /// يتابع محفظة العميل لحظياً؛ يُصدر null إذا لم تُنشأ بعد.
  Stream<WalletAccount?> watch(String uid);

  Future<WalletAccount?> fetch(String uid);
}

class FirestoreWalletRepository implements WalletRepository {
  FirestoreWalletRepository(this._firestore);

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      _firestore.collection('wallets').doc(uid);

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
}

/// نسخة تطوير ببيانات تجريبية، لتشغيل الواجهة بدون Firebase.
class DevWalletRepository implements WalletRepository {
  @override
  Stream<WalletAccount?> watch(String uid) => Stream.value(_demo(uid));

  @override
  Future<WalletAccount?> fetch(String uid) async => _demo(uid);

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
