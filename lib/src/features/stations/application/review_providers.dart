import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../profile/application/profile_providers.dart';
import '../domain/product.dart';
import 'station_providers.dart';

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
      final name =
          ref.read(currentProfileProvider).value?.fullName ?? 'عميل';
      await ref.read(stationRepositoryProvider).submitReview(
            stationId,
            Review(
              id: '',
              authorId: uid,
              authorName: name,
              rating: rating,
              comment: comment.trim(),
              createdAt: DateTime.now(),
            ),
          );
    });
    state = result;
    return !result.hasError;
  }
}
