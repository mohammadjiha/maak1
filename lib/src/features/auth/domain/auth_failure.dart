/// خطأ مصادقة برسالة عربية جاهزة للعرض.
class AuthFailure implements Exception {
  const AuthFailure(this.message, [this.code]);

  final String message;

  /// رمز الخطأ الأصلي، تستخدمه الواجهة لعرض إجراء مناسب.
  final String? code;

  /// البريد مستخدم في حساب قائم؛ الإجراء المنطقي هو تسجيل الدخول.
  bool get isEmailAlreadyInUse => code == 'email-already-in-use';

  /// الرقم مسجّل بحساب آخر: لا يُربط بحسابين.
  bool get isLinkedToAnotherAccount => code == 'credential-already-in-use';

  /// Firebase يطلب دخولاً حديثاً قبل العمليات الحساسة (حذف الحساب).
  bool get requiresRecentLogin => code == 'requires-recent-login';

  /// بعض أعطال Firebase تصل برمز عام (`unknown` أو `internal-error`)
  /// والسبب الحقيقي مذكور في نص الرسالة فقط.
  factory AuthFailure.fromException(String code, String? message) {
    final details = message ?? '';
    if (details.contains('BILLING_NOT_ENABLED')) {
      return const AuthFailure(
        'خدمة الرسائل غير مفعّلة على حساب التطبيق. استخدم البريد الإلكتروني حالياً.',
      );
    }
    if (details.contains('region enabled')) {
      return const AuthFailure(
        'إرسال الرسائل غير متاح لهذه الدولة حالياً. استخدم البريد الإلكتروني.',
      );
    }
    return AuthFailure.fromCode(code);
  }

  /// يحوّل رموز أخطاء Firebase إلى رسائل مفهومة للمستخدم.
  factory AuthFailure.fromCode(String code) {
    return AuthFailure(switch (code) {
      'invalid-phone-number' => 'رقم الهاتف غير صحيح.',
      'invalid-verification-code' => 'الرمز غير صحيح، حاول مرة أخرى.',
      'session-expired' || 'invalid-verification-id' =>
        'انتهت صلاحية الرمز، اطلب رمزاً جديداً.',
      'missing-verification-code' => 'أدخل رمز التحقق.',
      'missing-phone-number' => 'أدخل رقم هاتفك.',
      'captcha-check-failed' ||
      'web-context-cancelled' ||
      'web-context-already-presented' =>
        'لم يكتمل التحقق الأمني، حاول مرة أخرى.',
      'operation-not-allowed' =>
        'تسجيل الدخول بهذه الطريقة غير مفعّل حالياً. جرّب البريد الإلكتروني.',
      'app-not-authorized' ||
      'missing-client-identifier' ||
      'invalid-app-credential' =>
        'التطبيق غير مُصرّح له بالتحقق من الرقم. تواصل مع الدعم.',
      'billing-not-enabled' =>
        'خدمة الرسائل غير مفعّلة حالياً. جرّب البريد الإلكتروني.',
      'too-many-requests' => 'محاولات كثيرة، انتظر قليلاً ثم أعد المحاولة.',
      'quota-exceeded' => 'تم تجاوز الحد المسموح، حاول لاحقاً.',
      'invalid-email' => 'صيغة البريد الإلكتروني غير صحيحة.',
      'email-already-in-use' => 'هذا البريد مسجّل مسبقاً.',
      'weak-password' => 'كلمة المرور ضعيفة، استخدم 6 أحرف على الأقل.',
      'user-not-found' || 'wrong-password' || 'invalid-credential' =>
        'البريد الإلكتروني أو كلمة المرور غير صحيحة.',
      'user-disabled' => 'هذا الحساب موقوف. تواصل مع الدعم.',
      'missing-email' || 'channel-error' => 'أكمل الحقول المطلوبة.',
      'credential-already-in-use' ||
      'account-exists-with-different-credential' =>
        'هذا الرقم أو البريد مرتبط بحساب آخر.',
      'provider-already-linked' => 'حسابك مربوط بهذه الطريقة من قبل.',
      'requires-recent-login' =>
        'لأمان حسابك، سجّل الخروج ثم ادخل من جديد وأعد المحاولة.',
      'user-token-expired' || 'invalid-user-token' || 'user-mismatch' =>
        'انتهت الجلسة، سجّل الدخول من جديد.',
      'network-request-failed' => 'تعذّر الاتصال، تحقّق من الإنترنت.',
      _ => 'حدث خطأ غير متوقع، حاول مرة أخرى.',
    }, code);
  }

  @override
  String toString() => message;
}
