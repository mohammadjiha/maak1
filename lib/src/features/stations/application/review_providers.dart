import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../orders/application/order_providers.dart';
import '../../orders/domain/order.dart';
import '../../profile/application/profile_providers.dart';
import '../domain/product.dart';
import 'station_providers.dart';

/// معرّفات الطلبات التي قيّمها العميل الحالي في هذه المحطة.
final reviewedOrderIdsProvider =
    Provider.family<Set<String>, String>((ref, stationId) {
  // من تقييمات العميل نفسه لا من آخر تقييمات المحطة: تقييمه القديم قد لا
  // يكون بينها، فيُعرض عليه تقييم الطلب مجدداً وترفضه القواعد.
  final reviews = ref.watch(myStationReviewsProvider(stationId)).value ??
      const <Review>[];
  return {
    for (final r in reviews)
      if (r.orderId.isNotEmpty) r.orderId,
  };
});

/// أهلية العميل لتقييم محطة: يجب أن يكون له طلب موصَّل منها لم يُقيَّم بعد
/// (تقييم واحد لكل طلب). يعيد معرّف أحدث طلب كهذا، وإلا null.
final reviewEligibilityProvider =
    Provider.family<String?, String>((ref, stationId) {
  final orders = ref.watch(myOrdersProvider).value ?? const <Order>[];
  final reviewed = ref.watch(reviewedOrderIdsProvider(stationId));
  for (final o in orders) {
    if (o.stationId == stationId &&
        o.status == OrderStatus.delivered &&
        !reviewed.contains(o.id)) {
      return o.id;
    }
  }
  return null;
});

/// هل يستطيع العميل تقييم هذه المحطة الآن؟
final canReviewStationProvider = Provider.family<bool, String>(
    (ref, stationId) => ref.watch(reviewEligibilityProvider(stationId)) != null);

/// يرسل تقييم العميل للمحطة إلى Firestore.
final submitReviewProvider =
    AsyncNotifierProvider<SubmitReviewController, void>(
  SubmitReviewController.new,
);

class SubmitReviewController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// [orderId] اختياري: عند التقييم من بطاقة طلب بعينه نربط التقييم به.
  Future<bool> submit({
    required String stationId,
    required double rating,
    required String comment,
    String? orderId,
  }) async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      final uid = ref.read(authStateProvider).value;
      if (uid == null) {
        throw Exception('انتهت الجلسة، سجّل الدخول من جديد.');
      }
      // لا يُسمح بالتقييم إلا لطلب موصَّل من هذه المحطة لم يُقيَّم بعد.
      final reviewed = ref.read(reviewedOrderIdsProvider(stationId));
      if (orderId != null && reviewed.contains(orderId)) {
        throw Exception('قيّمت هذا الطلب مسبقاً.');
      }
      final targetOrderId =
          orderId ?? ref.read(reviewEligibilityProvider(stationId));
      if (targetOrderId == null) {
        throw Exception('لا يمكنك التقييم إلا بعد استلام طلب من هذه المحطة.');
      }
      final profile = ref.read(currentProfileProvider).value;
      await ref.read(stationRepositoryProvider).submitReview(
            stationId,
            Review(
              id: '',
              authorId: uid,
              authorName: profile?.fullName ?? 'عميل',
              authorPhotoUrl: profile?.photoUrl ?? '',
              rating: rating,
              comment: comment.trim(),
              orderId: targetOrderId,
              createdAt: DateTime.now(),
            ),
          );
    });
    state = result;
    return !result.hasError;
  }
}
