import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/auth_repository.dart';

/// يُضبط في [main]: هل نجحت تهيئة Firebase؟
/// إن لم تنجح نستخدم نسخة تطوير محلية حتى تبقى الواجهات قابلة للتشغيل.
final firebaseReadyProvider = Provider<bool>((ref) => false);

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  if (ref.watch(firebaseReadyProvider)) {
    return FirebaseAuthRepository(FirebaseAuth.instance);
  }
  debugPrint('Firebase غير مهيّأ — يعمل التطبيق بوضع التطوير (رمز التحقق 123456)');
  return DevAuthRepository();
});

/// معرّف المستخدم الحالي، أو null إذا لم يسجّل الدخول.
final authStateProvider = StreamProvider<String?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});
