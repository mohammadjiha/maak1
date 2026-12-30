import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../onboarding/application/onboarding_providers.dart';

const _kDriverIntentKey = 'driver_signup_intent';

/// اختار «مندوب توصيل» في أول شاشة. المندوب حساب عميل عادي ينضم لمحطة
/// برمز دعوة، فهذا اختيار على الجهاز فقط: يوجّهه بعد الدخول إلى إدخال الرمز
/// بدل واجهة العميل. لا يمنح أي صلاحية (الصلاحيات في القواعد بحسب وثيقة
/// المندوب وحدها)، ويُمسح عند الانضمام أو باختيار المتابعة كعميل.
final driverSignupIntentProvider =
    NotifierProvider<DriverSignupIntentNotifier, bool>(
      DriverSignupIntentNotifier.new,
    );

class DriverSignupIntentNotifier extends Notifier<bool> {
  @override
  bool build() =>
      ref.watch(sharedPreferencesProvider).getBool(_kDriverIntentKey) ?? false;

  Future<void> set(bool value) async {
    if (state == value) return;
    state = value;
    final prefs = ref.read(sharedPreferencesProvider);
    if (value) {
      await prefs.setBool(_kDriverIntentKey, true);
    } else {
      await prefs.remove(_kDriverIntentKey);
    }
  }
}
