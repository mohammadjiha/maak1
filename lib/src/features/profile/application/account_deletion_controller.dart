import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../auth/domain/auth_failure.dart';

final accountDeletionProvider =
    AsyncNotifierProvider<AccountDeletionController, void>(
  AccountDeletionController.new,
);

/// يحذف حساب المستخدم وبياناته (مطلوب من App Store لأي تطبيق فيه تسجيل).
/// يحذف مستند المستخدم وعناوينه من Firestore ثم حساب المصادقة.
class AccountDeletionController extends AsyncNotifier<void> {
  @override
  void build() {}

  /// يعيد true عند النجاح. عند [AuthFailure] بالرمز requires-recent-login
  /// تُرمى ليعرض الواجهة رسالة «سجّل الدخول من جديد ثم أعد المحاولة».
  Future<bool> deleteAccount() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final auth = ref.read(authRepositoryProvider);
      final uid = auth.currentUserId;
      if (uid == null) {
        throw const AuthFailure('انتهت الجلسة، سجّل الدخول من جديد.');
      }

      if (ref.read(firebaseReadyProvider)) {
        final db = FirebaseFirestore.instance;
        // حذف العناوين (مجموعة فرعية) ثم مستند المستخدم.
        final addresses =
            await db.collection('users').doc(uid).collection('addresses').get();
        for (final d in addresses.docs) {
          await d.reference.delete();
        }
        await db.collection('users').doc(uid).delete();
      }

      // حذف حساب المصادقة (قد يرمي requires-recent-login).
      await auth.deleteCurrentUser();
    });
    return !state.hasError;
  }
}
