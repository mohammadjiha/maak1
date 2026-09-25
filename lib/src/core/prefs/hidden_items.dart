import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/application/auth_providers.dart';
import '../../features/onboarding/application/onboarding_providers.dart';

/// مجموعة معرّفات «مخفيّة» محلياً لكل مستخدم ضمن مساحة اسم معيّنة
/// (مثل: payments, messages, announcements). تُستخدم لإخفاء عناصر مشتقّة
/// من مصدر لا يملك المستخدم حذفه فعلياً (كطلباته أو إعلانات المشرف)، دون
/// المساس بالبيانات في Firebase.
final hiddenItemsProvider =
    NotifierProvider.family<HiddenItemsNotifier, Set<String>, String>(
  HiddenItemsNotifier.new,
);

class HiddenItemsNotifier extends FamilyNotifier<Set<String>, String> {
  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);
  late String _key;

  @override
  Set<String> build(String namespace) {
    final uid = ref.watch(authStateProvider).value ?? 'anon';
    _key = 'hidden_${namespace}_$uid';
    return (_prefs.getStringList(_key) ?? const <String>[]).toSet();
  }

  Future<void> hide(String id) async {
    if (state.contains(id)) return;
    final next = {...state, id};
    state = next;
    await _prefs.setStringList(_key, next.toList());
  }

  Future<void> unhide(String id) async {
    if (!state.contains(id)) return;
    final next = {...state}..remove(id);
    state = next;
    await _prefs.setStringList(_key, next.toList());
  }

  Future<void> clear() async {
    state = const {};
    await _prefs.remove(_key);
  }
}
