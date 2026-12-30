import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../stations/application/station_owner_providers.dart';
import '../domain/plan.dart';

FirebaseFirestore get _db => FirebaseFirestore.instance;

/// كل الباقات المفعّلة (يعرضها صاحب المحطة ليشترك).
final plansProvider = StreamProvider<List<Plan>>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return Stream.value(const []);
  return _db.collection('plans').snapshots().map((s) {
    final list =
        s.docs.map((d) => Plan.fromMap(d.id, d.data())).where((p) => p.active).toList();
    list.sort((a, b) => a.price.compareTo(b.price));
    return list;
  });
});

/// اشتراك صاحب المحطة الحالي: الأحدث النشط، وإلا الأحدث (قد يكون طلباً
/// بانتظار تفعيل الإدارة)، فلا يُخفي طلب جديد باقةً نشطة.
final mySubscriptionProvider = StreamProvider<Subscription?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return Stream.value(null);
  final uid = ref.watch(authStateProvider).value;
  if (uid == null) return Stream.value(null);
  return _db
      .collection('subscriptions')
      .where('ownerId', isEqualTo: uid)
      .snapshots()
      .map((s) {
    final list =
        s.docs.map((d) => Subscription.fromMap(d.id, d.data())).toList();
    list.sort((a, b) =>
        (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
    if (list.isEmpty) return null;
    for (final sub in list) {
      if (sub.isActive) return sub;
    }
    return list.first;
  });
});

/// اشتراك صاحب المحطة في باقة (ينشئ/يجدّد مستند subscriptions).
final subscribeProvider =
    AsyncNotifierProvider<SubscribeController, void>(SubscribeController.new);

class SubscribeController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> subscribe(Plan plan) async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      final uid = ref.read(authRepositoryProvider).currentUserId;
      if (uid == null) throw Exception('انتهت الجلسة.');
      final station = ref.read(myStationProvider).value;
      final now = DateTime.now();
      final expires = DateTime(
          now.year, now.month + plan.durationMonths, now.day);
      await _db.collection('subscriptions').add({
        'ownerId': uid,
        'stationId': station?.id ?? uid,
        'stationName': station?.name ?? '',
        'planId': plan.id,
        'planName': plan.name,
        'price': plan.price,
        'durationMonths': plan.durationMonths,
        'autoRenew': plan.autoRenew,
        // الباقة المدفوعة طلب بانتظار تفعيل الإدارة بعد الدفع؛ المجانية مباشرة.
        'status': plan.price > 0 ? 'pending' : 'active',
        'createdAt': FieldValue.serverTimestamp(),
        'expiresAt': Timestamp.fromDate(expires),
      });
    });
    state = result;
    return !result.hasError;
  }
}
