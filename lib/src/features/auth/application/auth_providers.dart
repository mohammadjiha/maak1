import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/notifications/push_service.dart';
import '../data/auth_repository.dart';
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
  debugPrint('Firebase غير مهيّأ — يعمل التطبيق بوضع التطوير');
  return DevAuthRepository();
});

/// معرّف المستخدم الحالي، أو null إذا لم يسجّل الدخول.
final authStateProvider = StreamProvider<String?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});

/// هل بريد المستخدم الحالي مؤكّد؟ شرط دخول العميل للتطبيق.
final emailConfirmedProvider =
    NotifierProvider<EmailConfirmedNotifier, bool>(EmailConfirmedNotifier.new);

class EmailConfirmedNotifier extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(authStateProvider);
    return ref.watch(authRepositoryProvider).isEmailVerified;
  }

  void markConfirmed() => state = true;
}
