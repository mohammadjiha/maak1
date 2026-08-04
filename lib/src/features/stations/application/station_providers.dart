import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/station_repository.dart';
import 'location_providers.dart';
import '../domain/product.dart';
import '../domain/station.dart';

final stationRepositoryProvider = Provider<StationRepository>((ref) {
  if (ref.watch(firebaseReadyProvider)) {
    return FirestoreStationRepository(FirebaseFirestore.instance);
  }
  return DevStationRepository();
});

final stationsProvider = StreamProvider<List<Station>>((ref) {
  return ref.watch(stationRepositoryProvider).watchAll();
});

/// نص البحث في اسم المحطة أو منطقتها.
final stationQueryProvider =
    NotifierProvider<StationQueryNotifier, String>(StationQueryNotifier.new);

class StationQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void set(String query) => state = query;
}

final stationSortProvider =
    NotifierProvider<StationSortNotifier, StationSort>(StationSortNotifier.new);

class StationSortNotifier extends Notifier<StationSort> {
  @override
  StationSort build() => StationSort.nearest;

  void select(StationSort sort) => state = sort;
}

/// المحطات بعد البحث والترتيب.
final visibleStationsProvider = Provider<List<Station>>((ref) {
  final stations = ref.watch(stationsProvider).value ?? const <Station>[];
  final query = ref.watch(stationQueryProvider).trim();
  final sort = ref.watch(stationSortProvider);
  final origin = ref.watch(userLocationProvider);

  final filtered = query.isEmpty
      ? [...stations]
      : stations
          .where(
            (s) => s.name.contains(query) || s.region.contains(query),
          )
          .toList();

  filtered.sort((a, b) => switch (sort) {
        StationSort.nearest => a
            .distanceKmFrom(origin.lat, origin.lng)
            .compareTo(b.distanceKmFrom(origin.lat, origin.lng)),
        StationSort.topRated => b.rating.compareTo(a.rating),
        StationSort.cheapest => a.deliveryFee.compareTo(b.deliveryFee),
      });

  return filtered;
});

/// منتجات محطة بعينها، كما يضبطها صاحبها.
final stationProductsProvider =
    StreamProvider.family<List<Product>, String>((ref, stationId) {
  return ref.watch(stationRepositoryProvider).watchProducts(stationId);
});

final stationReviewsProvider =
    StreamProvider.family<List<Review>, String>((ref, stationId) {
  return ref.watch(stationRepositoryProvider).watchReviews(stationId);
});

/// تصنيف المنتجات المعروض حالياً؛ null يعني "الكل".
final productCategoryProvider = NotifierProvider.family<
    ProductCategoryNotifier, ProductCategory?, String>(
  ProductCategoryNotifier.new,
);

class ProductCategoryNotifier extends Notifier<ProductCategory?> {
  ProductCategoryNotifier(this.stationId);

  final String stationId;

  @override
  ProductCategory? build() => null;

  void select(ProductCategory? category) => state = category;
}

/// محطة واحدة متابَعة لحظياً — تعديلات صاحبها تظهر للعميل فوراً.
final stationProvider =
    StreamProvider.family<Station?, String>((ref, stationId) {
  return ref.watch(stationRepositoryProvider).watchOne(stationId);
});
