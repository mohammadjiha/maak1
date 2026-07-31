import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';

import '../domain/auth_failure.dart';

/// واجهة المصادقة — تسمح باستبدال Firebase بنسخة تطوير محلية.
abstract class AuthRepository {
  Stream<String?> authStateChanges();
  String? get currentUserId;
  String? get currentUserEmail;
  String? get currentUserPhone;

  /// يرسل رمز التحقق ويعيد معرّف الجلسة المطلوب لإتمام التحقق.
  Future<String> sendOtp(String phoneE164);

  Future<void> verifyOtp({required String verificationId, required String code});

  Future<void> signInWithEmail({required String email, required String password});

  Future<void> registerWithEmail({required String email, required String password});

  Future<void> sendPasswordResetEmail(String email);

  Future<void> signOut();
}

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository(this._auth);

  final FirebaseAuth _auth;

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
  Future<String> sendOtp(String phoneE164) async {
    final completer = Completer<String>();

    await _auth.verifyPhoneNumber(
      phoneNumber: phoneE164,
      // على أندرويد قد يُكمل التحقق تلقائياً؛ نتجاهله هنا ونترك المستخدم يُدخل الرمز
      // حتى لا تُنهى العملية قبل أن يكتمل الـ completer.
      verificationCompleted: (_) {},
      verificationFailed: (e) {
        if (!completer.isCompleted) {
          completer.completeError(AuthFailure.fromCode(e.code));
        }
      },
      codeSent: (verificationId, _) {
        if (!completer.isCompleted) completer.complete(verificationId);
      },
      codeAutoRetrievalTimeout: (verificationId) {
        if (!completer.isCompleted) completer.complete(verificationId);
      },
      timeout: const Duration(seconds: 60),
    );

    return completer.future;
  }

  @override
  Future<void> verifyOtp({
    required String verificationId,
    required String code,
  }) async {
    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: code,
      );
      await _auth.signInWithCredential(credential);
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
  Future<void> signOut() => _auth.signOut();
}

/// نسخة محلية تعمل بدون مشروع Firebase، لتشغيل الواجهات أثناء التطوير.
/// رمز التحقق الثابت هو 123456.
class DevAuthRepository implements AuthRepository {
  static const devOtpCode = '123456';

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
  String? get currentUserPhone => _userId == null ? null : '+962790000000';

  void _emit(String? id) {
    _userId = id;
    _controller.add(id);
  }

  Future<void> _delay() => Future.delayed(const Duration(milliseconds: 700));

  @override
  Future<String> sendOtp(String phoneE164) async {
    await _delay();
    return 'dev-verification-id';
  }

  @override
  Future<void> verifyOtp({
    required String verificationId,
    required String code,
  }) async {
    await _delay();
    if (code != devOtpCode) {
      throw AuthFailure.fromCode('invalid-verification-code');
    }
    _emit('dev-user');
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
