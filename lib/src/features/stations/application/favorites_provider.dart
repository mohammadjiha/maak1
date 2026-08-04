import 'package:flutter_riverpod/flutter_riverpod.dart';

// مزود لإدارة معرفات المحطات المفضلة محلياً (في الذاكرة)
class FavoritesNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    return {};
  }

  void toggleFavorite(String stationId) {
    if (state.contains(stationId)) {
      state = {...state}..remove(stationId);
    } else {
      state = {...state, stationId};
    }
  }

  bool isFavorite(String stationId) {
    return state.contains(stationId);
  }
}

final favoritesProvider = NotifierProvider<FavoritesNotifier, Set<String>>(FavoritesNotifier.new);
