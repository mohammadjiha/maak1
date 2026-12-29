import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../../../core/notifications/push_service.dart';
import '../../../core/persistence/local_store.dart';
import '../../../core/persistence/screen_journal.dart';
import '../data/auth_repository.dart';
import '../data/sign_in_alert.dart';
import 'remember_me.dart';

/// يُضبط في [main]: هل نجحت تهيئة Firebase؟
/// إن لم تنجح نستخدم نسخة تطوير محلية حتى تبقى الواجهات قابلة للتشغيل.
final firebaseReadyProvider = Provider<bool>((ref) => false);

/// قارئ مزوّدات مشترك بين Ref وWidgetRef وProviderContainer.
typedef ProviderReader = T Function<T>(ProviderListenable<T> provider);

/// ما يُمسح من الجهاز عند تسجيل الخروج (والحساب [uid] ما يزال مسجّلاً):
/// آخر شاشة والرسائل غير المرسلة. السلال ومسودات الطلب والنماذج تبقى
/// مربوطة بحسابه وحده، فلا يراها من يدخل بعده، وتعود له إن دخل هو.
Future<void> clearSessionStateOnSignOut(
    ProviderReader read, String? uid) async {
  await read(rememberMeProvider).onSignedOut();
  if (uid == null) return;
  StartupIntent.handled.remove(uid);
  await read(localStoreProvider)
      .clearUser(uid, namespaces: kClearedOnLogout);
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  if (ref.watch(firebaseReadyProvider)) {
    return FirebaseAuthRepository(
      FirebaseAuth.instance,
      // الخروج يفصل توكن الجهاز عن الحساب: لا تصل إشعاراته لمن يدخل بعده،
      // ويمسح حالة الجلسة من الجهاز.
      beforeSignOut: () async {
        await clearSessionStateOnSignOut(
            ref.read, FirebaseAuth.instance.currentUser?.uid);
        if (!kIsWeb) await ref.read(pushServiceProvider).forgetDevice();
      },
      // إيميل «تسجيل دخول إلى حسابك» مع كل دخول ناجح.
      afterSignIn: () => SignInAlert().notify(),
    );
  }
  debugPrint('Firebase غير مهيّأ — يعمل التطبيق بوضع التطوير');
  late final DevAuthRepository dev;
  dev = DevAuthRepository(
    beforeSignOut: () =>
        clearSessionStateOnSignOut(ref.read, dev.currentUserId),
  );
  return dev;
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
