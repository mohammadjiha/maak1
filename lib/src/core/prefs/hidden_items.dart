import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/application/auth_providers.dart';
import '../../features/onboarding/application/onboarding_providers.dart';

/// إخفاء عناصر محلياً لكل مستخدم ضمن «مساحات أسماء» (payments, messages,
/// announcements, blocked_users, blocked_threads...). يُستخدم لإخفاء عناصر
/// مشتقّة من مصدر لا يملك المستخدم حذفه فعلياً، دون المساس ببيانات Firebase.
///
/// القراءة عبر [hiddenItemsProvider]‏(namespace) والتعديل عبر
/// [hiddenItemsControllerProvider].
/// طلبات أخفاها العميل من «طلباتي».
const kHiddenCustomerOrders = 'orders';

/// طلبات أخفاها صاحب المحطة من أرشيف طلباته.
const kHiddenStationOrders = 'station_orders';

final hiddenItemsControllerProvider =
    NotifierProvider<HiddenItemsController, int>(HiddenItemsController.new);

class HiddenItemsController extends Notifier<int> {
  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);
  String _uid = 'anon';

  @override
  int build() {
    // عند تبديل الحساب يتغيّر المفتاح فتُعاد القراءة.
    _uid = ref.watch(authStateProvider).value ?? 'anon';
    return 0; // عدّاد إصدار: يتغيّر عند أي تعديل ليُعيد بناء القرّاء.
  }

  String _key(String ns) => 'hidden_${ns}_$_uid';

  Set<String> read(String ns) =>
      (_prefs.getStringList(_key(ns)) ?? const <String>[]).toSet();

  Future<void> hide(String ns, String id) async {
    final set = read(ns)..add(id);
    await _prefs.setStringList(_key(ns), set.toList());
    state++;
  }

  Future<void> unhide(String ns, String id) async {
    final set = read(ns)..remove(id);
    await _prefs.setStringList(_key(ns), set.toList());
    state++;
  }

  /// إخفاء عدة عناصر بكتابة واحدة (للتحديد المتعدد).
  Future<void> hideAll(String ns, Iterable<String> ids) async {
    final set = read(ns)..addAll(ids);
    await _prefs.setStringList(_key(ns), set.toList());
    state++;
  }

  Future<void> unhideAll(String ns, Iterable<String> ids) async {
    final set = read(ns)..removeAll(ids);
    await _prefs.setStringList(_key(ns), set.toList());
    state++;
  }

  Future<void> clear(String ns) async {
    await _prefs.remove(_key(ns));
    state++;
  }
}

/// مجموعة المعرّفات المخفيّة ضمن مساحة اسم معيّنة. تُعاد القراءة تلقائياً
/// عند أي تعديل أو تبديل حساب.
final hiddenItemsProvider = Provider.family<Set<String>, String>((ref, ns) {
  ref.watch(hiddenItemsControllerProvider); // إعادة البناء عند التغيير
  return ref.read(hiddenItemsControllerProvider.notifier).read(ns);
});
