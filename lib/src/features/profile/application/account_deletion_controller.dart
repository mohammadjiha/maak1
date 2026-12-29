import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/notifications/push_service.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/domain/auth_failure.dart';
import '../../reports/application/reports_providers.dart';
import '../data/account_purge.dart';
import '../../account_type/domain/account_type.dart';
import 'profile_providers.dart';
import '../../restoration/saved_data.dart';

final accountPurgeProvider = Provider<AccountPurge>((ref) =>
    AccountPurge(FirebaseFirestore.instance, FirebaseStorage.instance));

/// هل الحساب الداخل محذوف نهائياً (حذفه صاحبه أو المشرف)؟ يُفحص حين لا
/// يوجد ملف شخصي، فلا يظهر لصاحب الحساب المحذوف «أكمل بياناتك».
final accountDeletedProvider = FutureProvider<bool>((ref) async {
  final uid = ref.watch(authStateProvider).value;
  if (uid == null || !ref.watch(firebaseReadyProvider)) return false;
  return ref.read(accountPurgeProvider).isDeleted(uid);
});

final accountDeletionProvider =
    AsyncNotifierProvider<AccountDeletionController, void>(
  AccountDeletionController.new,
);

/// الحذف النهائي للحساب (مطلوب من App Store وGoogle Play).
///
/// يُحذف حساب الدخول نفسه، والملف والعناوين والصور والمحادثات والتذاكر.
/// يبقى للحسابات المالية، بلا بيانات شخصية: الطلبات المنتهية والعمولات
/// والتسويات والمحفظة. التفاصيل في [AccountPurge].
class AccountDeletionController extends AsyncNotifier<void> {
  static const _recentLoginWindow = Duration(minutes: 4);

  @override
  void build() {}

  /// يعيد true عند النجاح. عند [AuthFailure] بالرمز requires-recent-login
  /// تُرمى ليعرض الواجهة رسالة «سجّل الدخول من جديد ثم أعد المحاولة»،
  /// وعند [DeletionBlocked] سبب المنع (طلب مفتوح أو عمولة غير مسدّدة).
  Future<bool> deleteAccount() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final auth = ref.read(authRepositoryProvider);
      final uid = auth.currentUserId;
      if (uid == null) {
        throw const AuthFailure('انتهت الجلسة، سجّل الدخول من جديد.');
      }

      // Firebase يرفض حذف حساب دخل منذ أكثر من ~5 دقائق. نفحص قبل مسح
      // أي بيانات، وإلا انمسحت البيانات وبقي حساب الدخول.
      _ensureRecentLogin();

      if (ref.read(firebaseReadyProvider)) {
        final purge = ref.read(accountPurgeProvider);
        final profile = ref.read(currentProfileProvider).value;
        final isOwner = profile?.accountType == AccountType.stationOwner;
        final stationId = isOwner ? ref.read(ownerStationIdProvider) : null;

        await purge.ensureNoOpenOrders(uid, stationId: stationId);
        if (stationId != null) {
          await purge.ensureNoUnpaidCommission(uid, stationId);
        }

        // نفصل توكن الجهاز قبل حذف الملف، فلا يُعاد إنشاؤه عند تجديد التوكن.
        if (!kIsWeb) await ref.read(pushServiceProvider).forgetDevice();
        await purge.markDeleted(
          uid,
          byAdmin: false,
          accountType: isOwner ? 'station_owner' : 'customer',
          stationId: stationId,
        );
        await purge.purge(uid, stationId: stationId);
      }

      await auth.deleteCurrentUser();
      await wipeDeviceDataForDeletedAccount(ref.read, uid);
    });
    return !state.hasError;
  }

  /// يكمل حذف حساب محذوف (انقطع حذفه، أو حذفه المشرف) عند الدخول إليه:
  /// يمسح ما بقي ثم يحذف حساب الدخول، فلا يعود صاحبه يدخل به.
  Future<bool> finishDeletion() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final auth = ref.read(authRepositoryProvider);
      final uid = auth.currentUserId;
      if (uid == null) return;
      if (!kIsWeb) await ref.read(pushServiceProvider).forgetDevice();
      try {
        await ref.read(accountPurgeProvider).purge(uid);
      } on FirebaseException {
        // ما بقي من البيانات يمسحه المشرف؛ المهم ألا يبقى حساب الدخول.
      }
      try {
        _ensureRecentLogin();
        await auth.deleteCurrentUser();
        await wipeDeviceDataForDeletedAccount(ref.read, uid);
      } on AuthFailure {
        await auth.signOut();
      }
    });
    return !state.hasError;
  }

  void _ensureRecentLogin() {
    final signedInAt = ref.read(authRepositoryProvider).lastSignInTime;
    if (signedInAt == null ||
        DateTime.now().difference(signedInAt) > _recentLoginWindow) {
      throw const AuthFailure(
        'لأمان حسابك، سجّل الخروج ثم ادخل من جديد وأعد المحاولة.',
        'requires-recent-login',
      );
    }
  }
}
