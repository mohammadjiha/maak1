import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';

import '../domain/auth_failure.dart';

/// جلسة تحقق برقم الهاتف.
class OtpSession {
  const OtpSession({
    required this.verificationId,
    this.resendToken,
    this.autoVerified = false,
  });

  final String verificationId;

  /// رمز يمرّره Firebase لإعادة الإرسال دون بدء تدفّق تحقق جديد.
  final int? resendToken;

  /// تحقق أندرويد من الرقم فوراً دون رسالة، فلا رمز يُدخل ولا شاشة رمز.
  final bool autoVerified;
}

/// يُستدعى بعد دخول تلقائي (أندرويد التقط الرمز أو تحقق فوراً)؛
/// [isNewUser] كما في [AuthRepository.verifyOtp].
typedef AutoVerifiedCallback = Future<void> Function(bool isNewUser);

/// واجهة المصادقة — تسمح باستبدال Firebase بنسخة تطوير محلية.
abstract class AuthRepository {
  Stream<String?> authStateChanges();
  String? get currentUserId;
  String? get currentUserEmail;
  String? get currentUserPhone;

  /// وقت آخر دخول للمستخدم الحالي؛ Firebase يطلب دخولاً حديثاً لحذف الحساب.
  DateTime? get lastSignInTime;

  /// يرسل رمز التحقق. [resendToken] يُمرّر عند إعادة الإرسال،
  /// و[onAutoVerified] تُستدعى إذا التقط أندرويد الرمز وسجّل الدخول تلقائياً.
  /// [isCurrent] يمنع تحققاً تلقائياً متأخراً لمحاولة قديمة (رقم عدّله
  /// المستخدم أو شاشة تركها) من تسجيل الدخول بدل المحاولة الحالية.
  Future<OtpSession> sendOtp(
    String phoneE164, {
    int? resendToken,
    AutoVerifiedCallback? onAutoVerified,
    bool Function()? isCurrent,
  });

  /// يتحقق من الرمز ويعيد true إن كان الحساب أُنشئ للتوّ.
  Future<bool> verifyOtp({
    required String verificationId,
    required String code,
  });

  /// يرسل رمزاً لربط [phoneE164] بالحساب المفتوح بدل الدخول به.
  Future<OtpSession> sendLinkOtp(
    String phoneE164, {
    int? resendToken,
    AutoVerifiedCallback? onAutoVerified,
    bool Function()? isCurrent,
  });

  /// يتحقق من الرمز ويربط الرقم بالحساب المفتوح (نفس uid). الرقم المسجّل
  /// بحساب آخر يُرفض بالرمز `credential-already-in-use`.
  Future<void> linkPhone({
    required String verificationId,
    required String code,
  });

  /// بعد رفض الربط لأن الرقم لحساب آخر: يحذف الحساب المفتوح (جديد بلا ملف،
  /// على المستدعي التأكد) ويدخل حساب الرقم الذي أثبته صاحبه للتوّ. يعيد false
  /// إن احتاج الدخول رمزاً جديداً، ويكون المستخدم عندها خارج الحساب.
  Future<bool> switchToLinkedAccount();

  /// يضيف بريداً وكلمة مرور للحساب المفتوح (حساب جوال) ويرسل رابط التأكيد.
  Future<void> linkEmail({required String email, required String password});

  /// هل أكّد صاحب الحساب بريده بالرابط؟
  bool get isEmailVerified;

  /// يحذف الحساب الحالي — يُستخدم للتراجع عن حساب أُنشئ بالخطأ.
  Future<void> deleteCurrentUser();

  Future<void> signInWithEmail({required String email, required String password});

  Future<void> registerWithEmail({required String email, required String password});

  Future<void> sendPasswordResetEmail(String email);

  /// هل للحساب كلمة مرور؟ حساب الجوال يدخل برمز SMS فقط، فلا كلمة مرور له.
  bool get hasPassword;

  /// حساب بريد لم يؤكّد صاحبه بريده بعد (الضغط على رابط التأكيد). الحساب
  /// المربوط برقم مؤكَّد هويته مثبتة بالرقم، فلا يُقفل بانتظار الرابط.
  bool get needsEmailVerification;

  /// يرسل رابط تأكيد البريد للبريد المسجّل في الحساب الحالي.
  Future<void> sendEmailVerification();

  /// يحدّث بيانات الحساب من الخادم ويعيد true إن أُكّد البريد.
  Future<bool> reloadEmailVerified();

  /// يجدّد رمز الجلسة. بعد تأكيد البريد يبقى الرمز القديم يقول «غير مؤكّد»
  /// حتى ساعة، فترفض قواعد الخادم إنشاء الملف رغم أن البريد تأكّد.
  Future<void> refreshSession();

  /// يغيّر كلمة المرور بعد التحقق من الحالية. Firebase يُلغي جلسات الحساب
  /// على الأجهزة الأخرى بعد التغيير، والقديمة تُرفض بكل الواجهات.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });

  Future<void> signOut();
}

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository(this._auth, {this.beforeSignOut, this.afterSignIn});

  final FirebaseAuth _auth;

  /// يُنفَّذ والمستخدم ما يزال مسجّلاً (مثل فصل توكن الإشعارات عن حسابه).
  final Future<void> Function()? beforeSignOut;

  /// يُنفَّذ بعد كل دخول ناجح (بريد أو رمز جوال) دون انتظاره، مثل طلب إيميل
  /// تنبيه الدخول. إنشاء حساب جديد بالبريد ما بيعتبر دخولاً.
  final Future<void> Function()? afterSignIn;

  void _signedIn() {
    final hook = afterSignIn;
    if (hook != null) unawaited(hook());
  }

  @override
  Stream<String?> authStateChanges() =>
      _auth.authStateChanges().map((user) => user?.uid);

  @override
  String? get currentUserId => _auth.currentUser?.uid;

  @override
  String? get currentUserEmail => _auth.currentUser?.email;

  @override
  String? get currentUserPhone => _auth.currentUser?.phoneNumber;

  @override
  DateTime? get lastSignInTime => _auth.currentUser?.metadata.lastSignInTime;

  /// أقصى انتظار لرد Firebase على طلب الرمز. التحقق الأمني (reCAPTCHA) قد
  /// يُغلق دون أي رد، فيبقى زر الإرسال يدور للأبد بدون هذا الحد.
  static const _sendTimeout = Duration(seconds: 120);

  @override
  Future<OtpSession> sendOtp(
    String phoneE164, {
    int? resendToken,
    AutoVerifiedCallback? onAutoVerified,
    bool Function()? isCurrent,
  }) =>
      _sendCode(
        phoneE164,
        resendToken: resendToken,
        isCurrent: isCurrent,
        onCredential: (credential) async {
          final result = await _auth.signInWithCredential(credential);
          _signedIn();
          await onAutoVerified
              ?.call(result.additionalUserInfo?.isNewUser ?? false);
        },
      );

  @override
  Future<OtpSession> sendLinkOtp(
    String phoneE164, {
    int? resendToken,
    AutoVerifiedCallback? onAutoVerified,
    bool Function()? isCurrent,
  }) =>
      _sendCode(
        phoneE164,
        resendToken: resendToken,
        isCurrent: isCurrent,
        onCredential: (credential) async {
          await _linkPhoneCredential(credential);
          await onAutoVerified?.call(false);
        },
      );

  /// يطلب الرمز، و[onCredential] تستلم تحقق أندرويد التلقائي (دخول أو ربط).
  Future<OtpSession> _sendCode(
    String phoneE164, {
    required Future<void> Function(PhoneAuthCredential) onCredential,
    int? resendToken,
    bool Function()? isCurrent,
  }) async {
    final completer = Completer<OtpSession>();

    await _auth.verifyPhoneNumber(
      phoneNumber: phoneE164,
      forceResendingToken: resendToken,
      // أندرويد قد يلتقط الرمز من الرسالة ويكمل التحقق دون إدخال يدوي.
      verificationCompleted: (credential) async {
        // محاولة قديمة: لا ندخل برقم تركه المستخدم.
        if (isCurrent != null && !isCurrent()) return;
        try {
          await onCredential(credential);
          // التحقق الفوري يحدث أحياناً دون codeSent: ننهي الانتظار هنا.
          if (!completer.isCompleted) {
            completer.complete(
              const OtpSession(verificationId: '', autoVerified: true),
            );
          }
        } on FirebaseAuthException catch (e) {
          if (!completer.isCompleted) {
            completer.completeError(AuthFailure.fromCode(e.code));
          }
        } on AuthFailure catch (e) {
          if (!completer.isCompleted) completer.completeError(e);
        }
      },
      verificationFailed: (e) {
        if (!completer.isCompleted) {
          completer.completeError(
            AuthFailure.fromException(e.code, e.message),
          );
        }
      },
      codeSent: (verificationId, token) {
        if (!completer.isCompleted) {
          completer.complete(
            OtpSession(verificationId: verificationId, resendToken: token),
          );
        }
      },
      codeAutoRetrievalTimeout: (verificationId) {
        if (!completer.isCompleted) {
          completer.complete(OtpSession(verificationId: verificationId));
        }
      },
      timeout: const Duration(seconds: 60),
    );

    return completer.future.timeout(
      _sendTimeout,
      onTimeout: () => throw const AuthFailure(
        'لم يكتمل إرسال الرمز. تحقّق من الإنترنت وحاول مرة أخرى.',
      ),
    );
  }

  @override
  Future<bool> verifyOtp({
    required String verificationId,
    required String code,
  }) async {
    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: code,
      );
      final result = await _auth.signInWithCredential(credential);
      _signedIn();
      return result.additionalUserInfo?.isNewUser ?? false;
    } on FirebaseAuthException catch (e) {
      throw AuthFailure.fromCode(e.code);
    }
  }

  /// اعتماد رقم أثبته صاحبه ووُجد مربوطاً بحساب آخر.
  AuthCredential? _otherAccount;

  Future<void> _linkPhoneCredential(PhoneAuthCredential credential) async {
    final user = _auth.currentUser;
    if (user == null) throw AuthFailure.fromCode('user-token-expired');
    _otherAccount = null;
    try {
      await user.linkWithCredential(credential);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'credential-already-in-use') _otherAccount = e.credential;
      throw AuthFailure.fromCode(e.code);
    }
  }

  @override
  Future<void> linkPhone({
    required String verificationId,
    required String code,
  }) =>
      _linkPhoneCredential(PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: code,
      ));

  @override
  Future<bool> switchToLinkedAccount() async {
    final credential = _otherAccount;
    _otherAccount = null;
    try {
      await _auth.currentUser?.delete();
    } on FirebaseAuthException {
      // دخل منذ مدة أو انقطع الاتصال: يبقى حساباً بلا ملف ولا صلاحيات.
    }
    if (credential != null) {
      try {
        await _auth.signInWithCredential(credential);
        _signedIn();
        return true;
      } on FirebaseAuthException {
        // انتهت صلاحية الإثبات: يدخل برقمه برمز جديد.
      }
    }
    await signOut();
    return false;
  }

  @override
  Future<void> linkEmail({
    required String email,
    required String password,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw AuthFailure.fromCode('user-token-expired');
    try {
      await user.linkWithCredential(
        EmailAuthProvider.credential(email: email, password: password),
      );
    } on FirebaseAuthException catch (e) {
      throw AuthFailure.fromCode(
        e.code == 'credential-already-in-use' ? 'email-already-in-use' : e.code,
      );
    }
    try {
      await sendEmailVerification();
    } on AuthFailure {
      // يُعاد من شاشة طرق الدخول.
    }
  }

  @override
  bool get isEmailVerified => _auth.currentUser?.emailVerified ?? false;

  @override
  Future<void> deleteCurrentUser() async {
    try {
      await _auth.currentUser?.delete();
    } on FirebaseAuthException catch (e) {
      throw AuthFailure.fromCode(e.code);
    }
  }

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      await _auth.signInWithEmailAndPassword(email: email, password: password);
      _signedIn();
    } on FirebaseAuthException catch (e) {
      throw AuthFailure.fromCode(e.code);
    }
  }

  @override
  Future<void> registerWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthFailure.fromCode(e.code);
    }
    // رابط التأكيد يثبت أن البريد لصاحبه؛ التطبيق لا يفتح قبل الضغط عليه.
    // فشل الإرسال هنا لا يلغي الحساب: شاشة التأكيد فيها «إعادة الإرسال».
    try {
      await sendEmailVerification();
    } on AuthFailure {
      // يُعاد من شاشة التأكيد.
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      // قالب رسالة Firebase يتبع لغة الطلب: نطلبها بالعربي بدل الإنجليزي.
      await _auth.setLanguageCode('ar');
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      // لا نكشف لغير المسجّل إن كان البريد مسجّلاً: نفس رد النجاح للجميع.
      if (e.code == 'user-not-found') return;
      throw AuthFailure.fromCode(e.code);
    }
  }

  @override
  bool get hasPassword =>
      _auth.currentUser?.providerData
          .any((p) => p.providerId == EmailAuthProvider.PROVIDER_ID) ??
      false;

  @override
  bool get needsEmailVerification {
    final user = _auth.currentUser;
    return user != null &&
        hasPassword &&
        !user.emailVerified &&
        (user.phoneNumber ?? '').isEmpty;
  }

  @override
  Future<void> sendEmailVerification() async {
    try {
      await _auth.setLanguageCode('ar');
      await _auth.currentUser?.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      throw AuthFailure.fromCode(e.code);
    }
  }

  @override
  Future<bool> reloadEmailVerified() async {
    try {
      await _auth.currentUser?.reload();
    } on FirebaseAuthException catch (e) {
      throw AuthFailure.fromCode(e.code);
    }
    return !needsEmailVerification;
  }

  @override
  Future<void> refreshSession() async {
    try {
      await _auth.currentUser?.getIdToken(true);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure.fromCode(e.code);
    }
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    final email = user?.email;
    if (user == null || email == null || !hasPassword) {
      throw const AuthFailure('هذا الحساب يدخل برقم الجوال وما إله كلمة مرور.');
    }
    try {
      // Firebase يطلب دخولاً حديثاً لتغيير كلمة المرور؛ التحقق من الحالية
      // يحقق ذلك ويمنع من يمسك الجهاز مفتوحاً من تغييرها.
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: email, password: currentPassword),
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        throw AuthFailure('كلمة المرور الحالية غير صحيحة.', e.code);
      }
      throw AuthFailure.fromCode(e.code);
    }
    try {
      await user.updatePassword(newPassword);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure.fromCode(e.code);
    }
  }

  @override
  Future<void> signOut() async {
    await beforeSignOut?.call();
    await _auth.signOut();
  }
}

/// نسخة محلية تعمل بدون مشروع Firebase، لتشغيل الواجهات أثناء التطوير.
/// رمز التحقق الثابت هو 123456.
class DevAuthRepository implements AuthRepository {
  static const devOtpCode = '123456';

  final _controller = StreamController<String?>.broadcast();
  final _knownPhones = <String>{};
  String? _userId;
  String? _pendingPhone;

  @override
  Stream<String?> authStateChanges() async* {
    yield _userId;
    yield* _controller.stream;
  }

  @override
  String? get currentUserId => _userId;

  @override
  String? get currentUserEmail =>
      _userId == null ? null : _email ?? 'dev@maak.app';

  @override
  String? get currentUserPhone => _userId == null ? null : _pendingPhone;

  @override
  DateTime? get lastSignInTime => _userId == null ? null : _signedInAt;

  DateTime? _signedInAt;

  void _emit(String? id) {
    _userId = id;
    _signedInAt = id == null ? null : DateTime.now();
    _controller.add(id);
  }

  Future<void> _delay() => Future.delayed(const Duration(milliseconds: 700));

  @override
  Future<OtpSession> sendOtp(
    String phoneE164, {
    int? resendToken,
    AutoVerifiedCallback? onAutoVerified,
    bool Function()? isCurrent,
  }) async {
    await _delay();
    _pendingPhone = phoneE164;
    return const OtpSession(verificationId: 'dev-verification-id');
  }

  @override
  Future<bool> verifyOtp({
    required String verificationId,
    required String code,
  }) async {
    await _delay();
    if (code != devOtpCode) {
      throw AuthFailure.fromCode('invalid-verification-code');
    }
    _emit('dev-user');
    final phone = _pendingPhone ?? '';
    return _knownPhones.add(phone);
  }

  String? _linkingPhone;

  @override
  Future<OtpSession> sendLinkOtp(
    String phoneE164, {
    int? resendToken,
    AutoVerifiedCallback? onAutoVerified,
    bool Function()? isCurrent,
  }) async {
    await _delay();
    _linkingPhone = phoneE164;
    return const OtpSession(verificationId: 'dev-verification-id');
  }

  @override
  Future<void> linkPhone({
    required String verificationId,
    required String code,
  }) async {
    await _delay();
    if (code != devOtpCode) {
      throw AuthFailure.fromCode('invalid-verification-code');
    }
    if (!_knownPhones.add(_linkingPhone ?? '')) {
      throw AuthFailure.fromCode('credential-already-in-use');
    }
    _pendingPhone = _linkingPhone;
  }

  @override
  Future<bool> switchToLinkedAccount() async {
    await _delay();
    _passwords.remove(_email);
    _email = null;
    _pendingPhone = _linkingPhone;
    _emit('dev-user');
    return true;
  }

  @override
  Future<void> linkEmail({
    required String email,
    required String password,
  }) async {
    await _delay();
    if (_passwords.containsKey(email)) {
      throw AuthFailure.fromCode('email-already-in-use');
    }
    _passwords[email] = password;
    _email = email;
  }

  @override
  bool get isEmailVerified => hasPassword;

  @override
  Future<void> deleteCurrentUser() async {
    _knownPhones.remove(_pendingPhone);
    _emit(null);
  }

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    await _delay();
    final known = _passwords[email];
    if (password.length < 6 || (known != null && known != password)) {
      throw AuthFailure.fromCode('wrong-password');
    }
    _passwords[email] = password;
    _email = email;
    _pendingPhone = null;
    _emit('dev-user');
  }

  @override
  Future<void> registerWithEmail({
    required String email,
    required String password,
  }) async {
    await _delay();
    if (_passwords.containsKey(email)) {
      throw AuthFailure.fromCode('email-already-in-use');
    }
    _passwords[email] = password;
    _email = email;
    _pendingPhone = null;
    _emit('dev-user');
  }

  @override
  Future<void> sendPasswordResetEmail(String email) => _delay();

  /// كلمات مرور حسابات البريد في نسخة التطوير، لتجربة تغيير كلمة المرور.
  final _passwords = <String, String>{};
  String? _email;

  @override
  bool get hasPassword => _userId != null && _email != null;

  @override
  bool get needsEmailVerification => false;

  @override
  Future<void> sendEmailVerification() => _delay();

  @override
  Future<bool> reloadEmailVerified() async => true;

  @override
  Future<void> refreshSession() async {}

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _delay();
    final email = _email;
    if (_userId == null || email == null) {
      throw const AuthFailure('هذا الحساب يدخل برقم الجوال وما إله كلمة مرور.');
    }
    if (_passwords[email] != currentPassword) {
      throw const AuthFailure('كلمة المرور الحالية غير صحيحة.', 'wrong-password');
    }
    if (newPassword.length < 6) throw AuthFailure.fromCode('weak-password');
    _passwords[email] = newPassword;
  }

  @override
  Future<void> signOut() async {
    _email = null;
    _emit(null);
  }
}
