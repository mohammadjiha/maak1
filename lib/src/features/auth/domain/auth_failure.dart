/// خطأ مصادقة برسالة عربية جاهزة للعرض.
class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  /// يحوّل رموز أخطاء Firebase إلى رسائل مفهومة للمستخدم.
  factory AuthFailure.fromCode(String code) {
    return AuthFailure(switch (code) {
      'invalid-phone-number' => 'رقم الهاتف غير صحيح.',
      'invalid-verification-code' => 'الرمز غير صحيح، حاول مرة أخرى.',
      'session-expired' => 'انتهت صلاحية الرمز، اطلب رمزاً جديداً.',
      'operation-not-allowed' =>
        'تسجيل الدخول بهذه الطريقة غير مفعّل حالياً. جرّب البريد الإلكتروني.',
      'app-not-authorized' || 'missing-client-identifier' =>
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
      'user-disabled' => 'هذا الحساب موقوف.',
      'network-request-failed' => 'تعذّر الاتصال، تحقّق من الإنترنت.',
      _ => 'حدث خطأ غير متوقع، حاول مرة أخرى.',
    });
  }

  @override
  String toString() => message;
}
