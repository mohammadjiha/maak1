import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../domain/auth_failure.dart';

/// جلسة تحقق برقم الهاتف.
class OtpSession {
  const OtpSession({required this.verificationId, this.resendToken});

  final String verificationId;

  /// رمز يمرّره Firebase لإعادة الإرسال دون بدء تدفّق تحقق جديد.
  final int? resendToken;
}

/// واجهة المصادقة — تسمح باستبدال Firebase بنسخة تطوير محلية.
abstract class AuthRepository {
  Stream<String?> authStateChanges();
  String? get currentUserId;
  String? get currentUserEmail;
  String? get currentUserPhone;

  /// يرسل رمز التحقق. [resendToken] يُمرّر عند إعادة الإرسال،
  /// و[onAutoVerified] تُستدعى إذا التقط أندرويد الرمز وسجّل الدخول تلقائياً.
  Future<OtpSession> sendOtp(
    String phoneE164, {
    int? resendToken,
    VoidCallback? onAutoVerified,
  });

  /// يتحقق من الرمز ويعيد true إن كان الحساب أُنشئ للتوّ.
  Future<bool> verifyOtp({
    required String verificationId,
    required String code,
  });

  /// يحذف الحساب الحالي — يُستخدم للتراجع عن حساب أُنشئ بالخطأ.
  Future<void> deleteCurrentUser();

  Future<void> signInWithEmail({required String email, required String password});

  Future<void> registerWithEmail({required String email, required String password});

  Future<void> sendPasswordResetEmail(String email);

  Future<void> signOut();
}

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository(this._auth, {this.beforeSignOut});

  final FirebaseAuth _auth;

  /// يُنفَّذ والمستخدم ما يزال مسجّلاً (مثل فصل توكن الإشعارات عن حسابه).
  final Future<void> Function()? beforeSignOut;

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
  Future<OtpSession> sendOtp(
    String phoneE164, {
    int? resendToken,
    VoidCallback? onAutoVerified,
  }) async {
    final completer = Completer<OtpSession>();

    await _auth.verifyPhoneNumber(
      phoneNumber: phoneE164,
      forceResendingToken: resendToken,
      // أندرويد قد يلتقط الرمز من الرسالة ويكمل التحقق دون إدخال يدوي.
      verificationCompleted: (credential) async {
        try {
          await _auth.signInWithCredential(credential);
          onAutoVerified?.call();
        } on FirebaseAuthException catch (e) {
          if (!completer.isCompleted) {
            completer.completeError(AuthFailure.fromCode(e.code));
          }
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

    return completer.future;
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
      return result.additionalUserInfo?.isNewUser ?? false;
    } on FirebaseAuthException catch (e) {
      throw AuthFailure.fromCode(e.code);
    }
  }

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
      await _auth.sendPasswordResetEmail(email: email);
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
  String? get currentUserEmail => _userId == null ? null : 'dev@maak.app';

  @override
  String? get currentUserPhone => _userId == null ? null : _pendingPhone;

  void _emit(String? id) {
    _userId = id;
    _controller.add(id);
  }

  Future<void> _delay() => Future.delayed(const Duration(milliseconds: 700));

  @override
  Future<OtpSession> sendOtp(
    String phoneE164, {
    int? resendToken,
    VoidCallback? onAutoVerified,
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
    if (password.length < 6) throw AuthFailure.fromCode('wrong-password');
    _emit('dev-user');
  }

  @override
  Future<void> registerWithEmail({
    required String email,
    required String password,
  }) async {
    await _delay();
    _emit('dev-user');
  }

  @override
  Future<void> sendPasswordResetEmail(String email) => _delay();

  @override
  Future<void> signOut() async => _emit(null);
}
