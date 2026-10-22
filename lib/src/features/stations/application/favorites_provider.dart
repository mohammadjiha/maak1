import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../onboarding/application/onboarding_providers.dart';

/// يدير معرّفات المحطات المفضّلة ويحفظها على الجهاز (تبقى بعد إغلاق التطبيق).
class FavoritesNotifier extends Notifier<Set<String>> {
  static const _prefix = 'favorites_';

  String get _key {
    final uid = ref.read(authStateProvider).value ?? 'guest';
    return '$_prefix$uid';
  }

  @override
  Set<String> build() {
    // يُعاد البناء عند تغيّر المستخدم فتُحمّل مفضّلته الخاصة.
    ref.watch(authStateProvider);
    final prefs = ref.watch(sharedPreferencesProvider);
    return prefs.getStringList(_key)?.toSet() ?? <String>{};
  }

  void toggleFavorite(String stationId) {
    final next = {...state};
    if (!next.remove(stationId)) next.add(stationId);
    state = next;
    ref.read(sharedPreferencesProvider).setStringList(_key, next.toList());
  }

  /// إزالة/إرجاع عدة محطات دفعة واحدة (التحديد المتعدد وزر «تراجع»).
  Future<void> removeAll(Iterable<String> ids) async {
    final next = {...state}..removeAll(ids);
    state = next;
    await ref.read(sharedPreferencesProvider).setStringList(_key, next.toList());
  }

  Future<void> addAll(Iterable<String> ids) async {
    final next = {...state, ...ids};
    state = next;
    await ref.read(sharedPreferencesProvider).setStringList(_key, next.toList());
  }

  bool isFavorite(String stationId) => state.contains(stationId);
}

final favoritesProvider =
    NotifierProvider<FavoritesNotifier, Set<String>>(FavoritesNotifier.new);
