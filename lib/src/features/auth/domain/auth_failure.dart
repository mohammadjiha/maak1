/// خطأ مصادقة برسالة عربية جاهزة للعرض.
class AuthFailure implements Exception {
  const AuthFailure(this.message, [this.code]);

  final String message;

  /// رمز الخطأ الأصلي، تستخدمه الواجهة لعرض إجراء مناسب.
  final String? code;

  /// البريد مستخدم في حساب قائم؛ الإجراء المنطقي هو تسجيل الدخول.
  bool get isEmailAlreadyInUse => code == 'email-already-in-use';

  /// Firebase يطلب دخولاً حديثاً قبل العمليات الحساسة (حذف الحساب).
  bool get requiresRecentLogin => code == 'requires-recent-login';

  /// يحوّل رموز أخطاء Firebase إلى رسائل مفهومة للمستخدم.
  factory AuthFailure.fromCode(String code) {
    return AuthFailure(switch (code) {
      'operation-not-allowed' =>
        'تسجيل الدخول بهذه الطريقة غير مفعّل حالياً. تواصل مع الدعم.',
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
        'هذا البريد مرتبط بحساب آخر.',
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
