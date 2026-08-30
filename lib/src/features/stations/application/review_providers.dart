import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../orders/application/order_providers.dart';
import '../../orders/domain/order.dart';
import '../../profile/application/profile_providers.dart';
import '../domain/product.dart';
import 'station_providers.dart';

/// أهلية العميل لتقييم محطة: يجب أن يكون له طلب موصَّل منها.
/// يعيد معرّف أحدث طلب موصَّل إن وُجد، وإلا فارغاً.
final reviewEligibilityProvider =
    Provider.family<String?, String>((ref, stationId) {
  final orders = ref.watch(myOrdersProvider).value ?? const <Order>[];
  for (final o in orders) {
    if (o.stationId == stationId && o.status == OrderStatus.delivered) {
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

  Future<bool> submit({
    required String stationId,
    required double rating,
    required String comment,
  }) async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      final uid = ref.read(authStateProvider).value;
      if (uid == null) {
        throw Exception('انتهت الجلسة، سجّل الدخول من جديد.');
      }
      // لا يُسمح بالتقييم إلا لمن له طلب موصَّل من هذه المحطة.
      final orderId = ref.read(reviewEligibilityProvider(stationId));
      if (orderId == null) {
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
              orderId: orderId,
              createdAt: DateTime.now(),
            ),
          );
    });
    state = result;
    return !result.hasError;
  }
}
