import 'package:shared_preferences/shared_preferences.dart';

import '../../core/persistence/local_store.dart';
import '../auth/application/auth_providers.dart';
import '../onboarding/application/onboarding_providers.dart';
import '../orders/application/order_providers.dart';
import '../stations/application/cart_providers.dart';

/// طلب أُرسل في جلسة سابقة وتأكّدنا الآن أنه وصل للخادم.
class ReconciledOrder {
  const ReconciledOrder({
    required this.stationId,
    required this.stationName,
    required this.orderId,
    required this.orderNumber,
  });

  final String stationId;
  final String stationName;
  final String orderId;
  final String orderNumber;
}

/// عند فتح التطبيق: لكل محاولة إرسال محفوظة لم يصل ردّها (أُغلق التطبيق أو
/// انقطعت الشبكة بعد الضغط على «تأكيد الطلب») نسأل الخادم مباشرة:
///
/// - وصل الطلب: نطرح أصنافه المرسلة من سلة محطته وحدها، ونمسح المحاولة
///   ومسودة إتمام الطلب. لا شيء يُعاد إرساله.
/// - لم يصل: تبقى المحاولة كما هي، فإعادة الضغط تستعمل نفس معرّف الطلب
///   ولا تنشئ طلباً ثانياً أبداً.
/// - تعذّر السؤال (بلا إنترنت): لا نغيّر شيئاً ونعيد المحاولة في الفتح التالي.
///
/// لا يرسل أي طلب ولا يعالج أي دفعة.
Future<List<ReconciledOrder>> reconcilePendingCheckouts(
  ProviderReader read,
  String uid,
) async {
  final SharedPreferences prefs;
  try {
    prefs = read(sharedPreferencesProvider);
  } catch (_) {
    return const [];
  }
  final prefix = CheckoutAttempts.storageKey(uid, '');
  final stationIds = [
    for (final k in prefs.getKeys())
      if (k.startsWith(prefix)) k.substring(prefix.length),
  ];
  if (stationIds.isEmpty) return const [];

  final attempts = CheckoutAttempts.withPrefs(prefs);
  final repo = read(orderRepositoryProvider);
  final out = <ReconciledOrder>[];
  for (final stationId in stationIds) {
    final attempt = attempts.load(uid, stationId);
    if (attempt == null) {
      attempts.clear(uid, stationId);
      continue;
    }
    final bool reached;
    try {
      reached = await repo.existsOnServer(attempt.id);
    } catch (_) {
      continue;
    }
    if (!reached) continue;
    read(cartProvider(stationId).notifier).removePurchased(attempt.items);
    attempts.clear(uid, stationId);
    await read(localStoreProvider)
        .remove(uid, StoreNamespace.checkoutDraft, stationId);
    final order = await repo.watchOne(attempt.id).first.catchError((_) => null);
    out.add(
      ReconciledOrder(
        stationId: stationId,
        stationName: order?.stationName ?? 'المحطة',
        orderId: attempt.id,
        orderNumber: attempt.number,
      ),
    );
  }
  return out;
}
