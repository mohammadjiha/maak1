import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/payment_repository.dart';
import '../domain/payment_method_entry.dart';

final paymentRepositoryProvider = Provider<PaymentRepository>((ref) {
  if (ref.watch(firebaseReadyProvider)) {
    return FirestorePaymentRepository(FirebaseFirestore.instance);
  }
  return DevPaymentRepository();
});

/// وسائل دفع العميل الحالي، متابَعة لحظياً.
final paymentMethodsProvider =
    StreamProvider<List<PaymentMethodEntry>>((ref) {
  final uid = ref.watch(authStateProvider).value;
  if (uid == null) return Stream.value(const []);
  return ref.watch(paymentRepositoryProvider).watch(uid);
});

final paymentActionsProvider =
    AsyncNotifierProvider<PaymentActionsController, void>(
  PaymentActionsController.new,
);

class PaymentActionsController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> _run(Future<void> Function(String uid) action) async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      final uid = ref.read(authStateProvider).value;
      if (uid == null) throw Exception('انتهت الجلسة، سجّل الدخول من جديد.');
      await action(uid);
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> add(PaymentMethodEntry entry) =>
      _run((uid) => ref.read(paymentRepositoryProvider).add(uid, entry));

  Future<bool> delete(String id) =>
      _run((uid) => ref.read(paymentRepositoryProvider).delete(uid, id));

  Future<bool> setDefault(String id) =>
      _run((uid) => ref.read(paymentRepositoryProvider).setDefault(uid, id));
}
