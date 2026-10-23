import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/paging/fetch_limit.dart';

import '../../auth/application/auth_providers.dart';
import '../../onboarding/application/onboarding_providers.dart';
import '../data/wallet_local_cache.dart';
import '../data/wallet_repository.dart';
import '../domain/wallet_account.dart';
import '../domain/wallet_transaction.dart';

/// ينشئ للمستخدم الحالي وثيقة محفظة ابتدائية بأرصدة صفرية في Firestore،
/// فتتحوّل الشاشة من "لا توجد محفظة" إلى عرض المحفظة. الرصيد يبقى تحت إدارة
/// الخادم لاحقاً (القاعدة تسمح بالإنشاء بأرصدة صفرية فقط).
final createWalletProvider =
    AsyncNotifierProvider<CreateWalletController, void>(
  CreateWalletController.new,
);

class CreateWalletController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> create() async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      final uid = ref.read(authStateProvider).value;
      if (uid == null) {
        throw Exception('انتهت الجلسة، سجّل الدخول من جديد.');
      }
      // في وضع التطوير المحفظة التجريبية جاهزة مسبقاً.
      if (!ref.read(firebaseReadyProvider)) return;

      final code = (uid.hashCode & 0x7fffffff).toString().padLeft(8, '0');
      final publicId = '${code.substring(0, 4)}-${code.substring(4, 8)}';

      await FirebaseFirestore.instance.collection('wallets').doc(uid).set({
        'publicId': publicId,
        'balance': 0,
        'pendingBalance': 0,
        'lastTransactionAmount': 0,
        'dues': {'currentDebt': 0, 'suspensionLimit': 0},
        'paymentMethods': <dynamic>[],
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      });
    });
    state = result;
    return !result.hasError;
  }
}

/// مفتاح حدّ الجلب لسجل عمليات المحفظة.
const kWalletTxLimitKey = 'wallet_tx';

/// سجل عمليات محفظة المستخدم الحالي، متابَع لحظياً ومجلوب 5 بـ5 من الخادم.
final walletTransactionsProvider =
    StreamProvider.autoDispose<FetchedPage<WalletTransaction>>((ref) {
  final uid = ref.watch(authStateProvider).value;
  final limit = ref.watch(fetchLimitProvider(kWalletTxLimitKey));
  if (uid == null) return Stream.value(FetchedPage(const [], limit));
  return ref
      .watch(walletRepositoryProvider)
      .watchTransactions(uid, limit: limit + 1)
      .map((all) => FetchedPage(all, limit));
});

/// عمليات المحفظة: إيداع وسحب.
final walletActionsProvider =
    AsyncNotifierProvider<WalletActionsController, void>(
  WalletActionsController.new,
);

class WalletActionsController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> _apply(TxType type, double amount, String note) async {
    if (amount <= 0) return false;
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      final uid = ref.read(authStateProvider).value;
      if (uid == null) throw Exception('انتهت الجلسة، سجّل الدخول من جديد.');
      // لا يعدّل التطبيق الرصيد مباشرة: يرسل طلباً تراجعه الإدارة.
      await ref.read(walletRepositoryProvider).requestTransaction(
            uid,
            WalletTransaction(id: '', type: type, amount: amount, note: note),
          );
    });
    state = result;
    return !result.hasError;
  }

  /// هل تنتظر العمليات موافقة الإدارة (لصياغة رسالة النجاح)؟
  bool get needsApproval => ref.read(walletRepositoryProvider).requiresApproval;

  Future<bool> deposit(double amount, {String note = ''}) =>
      _apply(TxType.deposit, amount, note);

  Future<bool> withdraw(double amount, {String note = ''}) =>
      _apply(TxType.withdraw, amount, note);
}

/// مجموع طلبات السحب المعلّقة: محجوز من الرصيد حتى تبتّ فيه الإدارة.
double heldForWithdrawals(List<WalletRequest> pending) => pending
    .where((r) => r.type == TxType.withdraw)
    .fold<double>(0, (s, r) => s + r.amount);

/// طلبات الإيداع/السحب المعلّقة للمستخدم الحالي.
final pendingWalletRequestsProvider =
    StreamProvider<List<WalletRequest>>((ref) {
  final uid = ref.watch(authStateProvider).value;
  if (uid == null) return Stream.value(const []);
  return ref.watch(walletRepositoryProvider).watchPendingRequests(uid);
});

final walletRepositoryProvider = Provider<WalletRepository>((ref) {
  if (ref.watch(firebaseReadyProvider)) {
    return FirestoreWalletRepository(FirebaseFirestore.instance);
  }
  return DevWalletRepository();
});

final walletLocalCacheProvider = Provider<WalletLocalCache>((ref) {
  return WalletLocalCache(ref.watch(sharedPreferencesProvider));
});

/// محفظة العميل الحالي:
/// 1) تُبذر فوراً بآخر قيمة محفوظة على الجهاز (إن وُجدت).
/// 2) تتابع Firebase لحظياً، فيتغيّر العرض فور تغيّر البيانات في قاعدة البيانات.
/// 3) تحفظ كل تحديث جديد على الجهاز.
final currentWalletProvider = StreamProvider<WalletAccount?>((ref) {
  final uid = ref.watch(authStateProvider).value;
  if (uid == null) return Stream.value(null);

  final repo = ref.watch(walletRepositoryProvider);
  final cache = ref.watch(walletLocalCacheProvider);
  final controller = StreamController<WalletAccount?>();

  // القيمة المحفوظة محلياً تظهر فوراً قبل أول ردّ من Firebase.
  final cached = cache.read(uid);
  if (cached != null) controller.add(cached);

  final sub = repo.watch(uid).listen(
    (account) {
      if (account != null) {
        cache.write(uid, account);
      }
      controller.add(account);
    },
    onError: controller.addError,
  );

  ref.onDispose(() {
    sub.cancel();
    controller.close();
  });

  return controller.stream;
});
