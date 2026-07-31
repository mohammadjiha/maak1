import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/onboarding_page_data.dart';

const _kOnboardingSeenKey = 'onboarding_seen';

/// يُستبدل بقيمة فعلية عند إقلاع التطبيق في [main].
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider غير مهيّأ'),
);

/// هل أنهى المستخدم شاشات التعريف من قبل؟
final onboardingSeenProvider =
    NotifierProvider<OnboardingSeenNotifier, bool>(OnboardingSeenNotifier.new);

class OnboardingSeenNotifier extends Notifier<bool> {
  @override
  bool build() {
    return ref.watch(sharedPreferencesProvider).getBool(_kOnboardingSeenKey) ??
        false;
  }

  Future<void> markSeen() async {
    await ref.read(sharedPreferencesProvider).setBool(_kOnboardingSeenKey, true);
    state = true;
  }
}

/// الصفحة الحالية داخل شاشات التعريف.
final onboardingIndexProvider =
    NotifierProvider<OnboardingIndexNotifier, int>(OnboardingIndexNotifier.new);

class OnboardingIndexNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void set(int index) => state = index.clamp(0, onboardingPages.length - 1);

  bool get isLast => state == onboardingPages.length - 1;
}
