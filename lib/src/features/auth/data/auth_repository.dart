import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../domain/auth_failure.dart';

/// واجهة المصادقة — تسمح باستبدال Firebase بنسخة تطوير محلية.
abstract class AuthRepository {
  Stream<String?> authStateChanges();
  String? get currentUserId;
  String? get currentUserEmail;

  /// وقت آخر دخول للمستخدم الحالي؛ Firebase يطلب دخولاً حديثاً لحذف الحساب.
  DateTime? get lastSignInTime;

  /// يحذف حساب الدخول الحالي (من «حذف الحساب»).
  Future<void> deleteCurrentUser();

  Future<void> signInWithEmail({required String email, required String password});

  Future<void> registerWithEmail({required String email, required String password});

  Future<void> sendPasswordResetEmail(String email);

  /// هل للحساب كلمة مرور؟ جلسة مفتوحة لحساب جوال قديم ليست لها.
  bool get hasPassword;

  /// هل أكّد صاحب الحساب بريده بالرابط؟ شرط استخدام العميل
  /// للتطبيق، وشرط توثيق محطة صاحب المحطة.
  bool get isEmailVerified;

  /// يرسل رابط تأكيد البريد للبريد المسجّل في الحساب الحالي.
  Future<void> sendEmailVerification();

  /// يحدّث بيانات الحساب من الخادم ويعيد true إن أُكّد البريد.
  Future<bool> reloadEmailVerified();

  /// يغيّر كلمة المرور بعد التحقق من الحالية. Firebase يُلغي جلسات الحساب
  /// على الأجهزة الأخرى بعد التغيير، والقديمة تُرفض بكل الواجهات.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });

  Future<void> signOut();

  /// الويب فقط (لوحة المشرف): هل تبقى الجلسة بعد إغلاق المتصفح؟ على الجوال
  /// تبقى دائماً وتُدار «تذكرني» من التطبيق.
  Future<void> setWebSessionPersistence({required bool remember});
}

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository(this._auth, {this.beforeSignOut, this.afterSignIn});

  final FirebaseAuth _auth;

  /// يُنفَّذ والمستخدم ما يزال مسجّلاً (مثل فصل توكن الإشعارات عن حسابه).
  final Future<void> Function()? beforeSignOut;

  /// يُنفَّذ بعد كل دخول ناجح دون انتظاره، مثل طلب إيميل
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
  DateTime? get lastSignInTime => _auth.currentUser?.metadata.lastSignInTime;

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
  bool get isEmailVerified => _auth.currentUser?.emailVerified ?? false;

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
      // الخادم يقرأ التأكيد من رمز الجلسة، والقديم لا يحمله.
      if (isEmailVerified) await _auth.currentUser?.getIdToken(true);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure.fromCode(e.code);
    }
    return isEmailVerified;
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    final email = user?.email;
    if (user == null || email == null || !hasPassword) {
      throw const AuthFailure('هذا الحساب ما إله كلمة مرور.');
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

  @override
  Future<void> setWebSessionPersistence({required bool remember}) async {
    if (!kIsWeb) return;
    await _auth.setPersistence(
        remember ? Persistence.LOCAL : Persistence.SESSION);
  }
}

/// نسخة محلية تعمل بدون مشروع Firebase، لتشغيل الواجهات أثناء التطوير.
class DevAuthRepository implements AuthRepository {
  DevAuthRepository({this.beforeSignOut});

  final Future<void> Function()? beforeSignOut;

  final _controller = StreamController<String?>.broadcast();
  String? _userId;

  @override
  Stream<String?> authStateChanges() async* {
    yield _userId;
    yield* _controller.stream;
  }

  @override
  String? get currentUserId => _userId;

  @override
  String? get currentUserEmail => _userId == null ? null : 'dev@maak.app';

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
  Future<void> deleteCurrentUser() async {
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
  bool get isEmailVerified => hasPassword;

  @override
  Future<void> sendEmailVerification() => _delay();

  @override
  Future<bool> reloadEmailVerified() async => true;

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _delay();
    final email = _email;
    if (_userId == null || email == null) {
      throw const AuthFailure('هذا الحساب ما إله كلمة مرور.');
    }
    if (_passwords[email] != currentPassword) {
      throw const AuthFailure('كلمة المرور الحالية غير صحيحة.', 'wrong-password');
    }
    if (newPassword.length < 6) throw AuthFailure.fromCode('weak-password');
    _passwords[email] = newPassword;
  }

  @override
  Future<void> signOut() async {
    await beforeSignOut?.call();
    _email = null;
    _emit(null);
  }

  @override
  Future<void> setWebSessionPersistence({required bool remember}) async {}
}
