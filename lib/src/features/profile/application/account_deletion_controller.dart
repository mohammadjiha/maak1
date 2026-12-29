import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/notifications/push_service.dart';
import '../../alerts/data/alerts_remote.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/domain/auth_failure.dart';
import '../../reports/application/reports_providers.dart';

final accountDeletionProvider =
    AsyncNotifierProvider<AccountDeletionController, void>(
  AccountDeletionController.new,
);

/// يحذف حساب المستخدم وبياناته (مطلوب من App Store لأي تطبيق فيه تسجيل).
/// يحذف مستند المستخدم وعناوينه من Firestore ثم حساب المصادقة.
class AccountDeletionController extends AsyncNotifier<void> {
  static const _recentLoginWindow = Duration(minutes: 4);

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

      // Firebase يرفض حذف حساب دخل منذ أكثر من ~5 دقائق. نفحص قبل مسح
      // أي بيانات، وإلا حُذف الملف وبقي الحساب فيعود المستخدم لـ«أكمل بياناتك».
      final signedInAt = auth.lastSignInTime;
      if (signedInAt == null ||
          DateTime.now().difference(signedInAt) > _recentLoginWindow) {
        throw const AuthFailure(
          'لأمان حسابك، سجّل الخروج ثم ادخل من جديد وأعد المحاولة.',
          'requires-recent-login',
        );
      }

      if (ref.read(firebaseReadyProvider)) {
        // نفصل توكن الجهاز قبل حذف الملف، فلا يُعاد إنشاؤه عند تجديد التوكن.
        if (!kIsWeb) await ref.read(pushServiceProvider).forgetDevice();
        final db = FirebaseFirestore.instance;
        // محطة صاحب الحساب تُغلق قبل حذف ملفه: بعده لا يملك تعديلها، وتبقى
        // تستقبل طلبات لا أحد يعالجها. حذفها النهائي للمشرف.
        final stationId = ref.read(ownerStationIdProvider);
        if (stationId != null) {
          final station = db.collection('stations').doc(stationId);
          final snapshot =
              await station.get(const GetOptions(source: Source.server));
          if (snapshot.exists &&
              snapshot.data()!['isOpen'] == true &&
              !(snapshot.data()!['blocked'] as bool? ?? false)) {
            await station.update({'isOpen': false});
          }
        }
        // سجل التنبيهات على الحساب.
        await FirestoreAlertsRemote(db).clear(uid);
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
