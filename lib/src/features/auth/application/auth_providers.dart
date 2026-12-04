import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/notifications/push_service.dart';
import '../data/auth_repository.dart';
import '../data/phone_index_repository.dart';
import '../data/sign_in_alert.dart';

/// يُضبط في [main]: هل نجحت تهيئة Firebase؟
/// إن لم تنجح نستخدم نسخة تطوير محلية حتى تبقى الواجهات قابلة للتشغيل.
final firebaseReadyProvider = Provider<bool>((ref) => false);

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  if (ref.watch(firebaseReadyProvider)) {
    return FirebaseAuthRepository(
      FirebaseAuth.instance,
      // الخروج يفصل توكن الجهاز عن الحساب: لا تصل إشعاراته لمن يدخل بعده.
      beforeSignOut: kIsWeb
          ? null
          : () => ref.read(pushServiceProvider).forgetDevice(),
      // إيميل «تسجيل دخول إلى حسابك» مع كل دخول ناجح.
      afterSignIn: () => SignInAlert().notify(),
    );
  }
  debugPrint('Firebase غير مهيّأ — يعمل التطبيق بوضع التطوير (رمز التحقق 123456)');
  return DevAuthRepository();
});

final phoneIndexRepositoryProvider = Provider<PhoneIndexRepository>((ref) {
  if (ref.watch(firebaseReadyProvider)) {
    return FirestorePhoneIndexRepository(FirebaseFirestore.instance);
  }
  return DevPhoneIndexRepository();
});

/// معرّف المستخدم الحالي، أو null إذا لم يسجّل الدخول.
final authStateProvider = StreamProvider<String?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});

/// حساب بريد لم يُؤكَّد بعد: التطبيق يعرض شاشة التأكيد بدل الواجهة.
/// يُعاد حسابه عند تغيّر المستخدم، وشاشة التأكيد تبطله بعد إعادة التحميل.
final needsEmailVerificationProvider = Provider<bool>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(authRepositoryProvider).needsEmailVerification;
});
