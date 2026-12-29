import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../onboarding/application/onboarding_providers.dart';
import 'auth_providers.dart';

/// «تذكرني» على الجهاز.
///
/// - مفعّل (الافتراضي): يبقى الحساب مسجّلاً بعد إغلاق التطبيق وفتحه (جلسة
///   Firebase نفسها، محفوظة بأمان من النظام)، ويُملأ البريد في شاشة الدخول.
/// - معطّل: الجلسة تنتهي عند إغلاق التطبيق كلياً. العودة من الخلفية لا
///   تطلب الدخول، أما الفتح من جديد (بعد إزالته من التطبيقات الأخيرة أو
///   إعادة تشغيل الجهاز) فيطلبه. البريد لا يُحفظ.
///
/// كلمة المرور لا تُحفظ هنا أبداً: حفظها مسؤولية مدير كلمات المرور في النظام
/// (Google Password Manager / iCloud Keychain) عبر الملء التلقائي.
class RememberMe {
  RememberMe(this._prefs);

  final SharedPreferences? _prefs;

  static const kEnabledKey = 'auth.remember_me';
  static const kEmailKey = 'auth.remembered_email';

  /// uid جلسة يجب أن تنتهي عند الإقلاع البارد التالي («تذكرني» معطّل).
  static const kEphemeralUidKey = 'auth.ephemeral_session_uid';

  bool get enabled => _prefs?.getBool(kEnabledKey) ?? true;

  String get rememberedEmail =>
      enabled ? (_prefs?.getString(kEmailKey) ?? '') : '';

  /// بعد دخول ناجح.
  Future<void> onSignedIn({
    required String uid,
    required String email,
    required bool remember,
  }) async {
    final prefs = _prefs;
    if (prefs == null) return;
    await prefs.setBool(kEnabledKey, remember);
    if (remember) {
      await prefs.setString(kEmailKey, email.trim());
      await prefs.remove(kEphemeralUidKey);
    } else {
      await prefs.remove(kEmailKey);
      await prefs.setString(kEphemeralUidKey, uid);
    }
  }

  /// عند الخروج الصريح: لا جلسة لتُنهى بعده. البريد يبقى إن كان «تذكرني»
  /// مفعّلاً (ليس سراً، ويمكن مسحه من [forgetEmail]).
  Future<void> onSignedOut() async => _prefs?.remove(kEphemeralUidKey);

  /// «مسح البيانات المحفوظة»: ينسى البريد أيضاً.
  Future<void> forgetEmail() async => _prefs?.remove(kEmailKey);

  /// هل يجب إنهاء جلسة [currentUid] الآن لأنها فُتحت بلا «تذكرني»؟
  /// يُسأل مرة واحدة عند الإقلاع البارد.
  bool shouldEndOnColdStart(String? currentUid) {
    if (currentUid == null) return false;
    return _prefs?.getString(kEphemeralUidKey) == currentUid;
  }
}

final rememberMeProvider = Provider<RememberMe>((ref) {
  try {
    return RememberMe(ref.watch(sharedPreferencesProvider));
  } catch (_) {
    return RememberMe(null);
  }
});

/// يطبّق سياسة «تذكرني» مرة عند الإقلاع البارد، قبل أن تظهر أي شاشة من
/// داخل الحساب: جلسة فُتحت بلا «تذكرني» تُغلق (خروج عادي يفصل الإشعارات)،
/// فيظهر الدخول بدل محتوى الحساب. القيمة true عند الانتهاء.
final coldStartSessionPolicyProvider = FutureProvider<bool>((ref) async {
  final uid = await ref.read(authStateProvider.future);
  final remember = ref.read(rememberMeProvider);
  if (remember.shouldEndOnColdStart(uid)) {
    debugPrint('انتهت جلسة بلا «تذكرني» عند إعادة الفتح');
    await ref.read(authRepositoryProvider).signOut();
  }
  return true;
});
