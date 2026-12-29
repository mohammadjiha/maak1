import '../../core/persistence/local_store.dart';
import '../auth/application/auth_providers.dart';
import '../auth/application/remember_me.dart';
import '../onboarding/application/onboarding_providers.dart';
import '../orders/application/order_providers.dart';
import '../stations/application/cart_providers.dart';

/// «مسح البيانات المحفوظة على هذا الجهاز» للحساب الحالي: ينسى البريد
/// المحفوظ بـ«تذكرني»، وآخر شاشة، والتبويب، وكل المسودات (إتمام الطلب،
/// الرسائل، النماذج). لا يمسح:
/// - السلال: محتوى اختاره العميل ويُفرَّغ من السلة نفسها.
/// - محاولات إرسال لم يُعرف مصيرها: مسحها قد يكرّر طلباً وصل فعلاً.
/// - الجلسة نفسها: للخروج زر «تسجيل الخروج».
Future<void> clearSavedDeviceData(ProviderReader read) async {
  await read(rememberMeProvider).forgetEmail();
  final uid = read(authRepositoryProvider).currentUserId;
  if (uid == null) return;
  await read(localStoreProvider).clearUser(uid);
}

/// حساب حُذف نهائياً: لا يبقى منه شيء على الجهاز، ولا حتى سلاله ومحاولات
/// طلبه (لا حساب يُستعاد له شيء بعد الآن).
Future<void> wipeDeviceDataForDeletedAccount(
    ProviderReader read, String uid) async {
  await clearSavedDeviceData(read);
  await read(localStoreProvider).clearUser(uid);
  try {
    final prefs = read(sharedPreferencesProvider);
    final attempts = CheckoutAttempts.storageKey(uid, '');
    for (final k in prefs.getKeys().toList()) {
      if (k == cartsStorageKey(uid) || k.startsWith(attempts)) {
        await prefs.remove(k);
      }
    }
  } catch (_) {
    // بلا تخزين مهيّأ (اختبارات): لا شيء على الجهاز أصلاً.
  }
}
