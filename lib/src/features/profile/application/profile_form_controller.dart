import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../account_type/domain/account_type.dart';
import '../../addresses/application/address_providers.dart';
import '../../addresses/domain/address.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/domain/auth_failure.dart';
import '../domain/user_profile.dart';
import 'profile_providers.dart';

final profileFormControllerProvider =
    AsyncNotifierProvider<ProfileFormController, void>(
  ProfileFormController.new,
);

/// يحفظ بيانات المستخدم بعد نجاح المصادقة.
class ProfileFormController extends AsyncNotifier<void> {
  @override
  void build() {}

  Future<bool> submit({
    required String fullName,
    required AccountType accountType,
    required String city,
    required String district,
    required String region,
    String email = '',
    String phone = '',
    double? latitude,
    double? longitude,
  }) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final uid = ref.read(authRepositoryProvider).currentUserId;
      if (uid == null) {
        throw const AuthFailure('انتهت الجلسة، سجّل الدخول من جديد.');
      }

      await ref.read(profileRepositoryProvider).save(
            UserProfile(
              uid: uid,
              fullName: fullName,
              email: email,
              phone: phone,
              accountType: accountType,
              city: city,
              district: district,
              region: region,
              latitude: latitude,
              longitude: longitude,
              createdAt: DateTime.now(),
            ),
          );

      // للعميل: نبذر عنوان توصيل افتراضي من بيانات التسجيل، فيصبح دفتر
      // العناوين هو المصدر الوحيد لموقع التوصيل (الطلب يقرأ منه).
      if (accountType == AccountType.customer) {
        await ref.read(addressRepositoryProvider).add(
              uid,
              Address(
                id: '',
                label: 'المنزل',
                city: city,
                district: district,
                region: region,
                phone: phone,
                latitude: latitude,
                longitude: longitude,
                isDefault: true,
              ),
            );
      }
    });
    return !state.hasError;
  }
}
