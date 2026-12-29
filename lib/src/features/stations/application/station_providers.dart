import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/paging/fetch_limit.dart';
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

  // نعرض للعميل المحطات الموثّقة فقط، التي لها موقع وغير محظورة — كي لا يطلب
  // من محطة صاحبها لا يزال قيد المراجعة ولا يستطيع معالجة الطلب.
  // ومع Firebase: المحطة بلا صاحب حساب (ownerId) كالمحطات التجريبية من
  // tool/seed_stations.js لا أحد يستقبل طلبها، والقواعد ترفضه، فلا نعرضها.
  final live = ref.watch(firebaseReadyProvider);
  final located = stations
      .where((s) => s.hasLocation && isCustomerVisible(s, live: live));

  final filtered = located.where((s) => stationMatchesQuery(s, query));
  return sortStations(filtered, sort, origin.lat, origin.lng);
});

/// هل يراها العميل ويطلب منها؟ موثّقة وغير محظورة/محذوفة، ومع Firebase لها
/// صاحب حساب. نفس الشرط للقائمة ولصفحة المحطة المفتوحة: محطة أوقفها المشرف
/// وهي مفتوحة أمام العميل تختفي منها كما تختفي من القائمة.
bool isCustomerVisible(Station s, {required bool live}) =>
    !s.blocked && s.isVerified && (!live || s.ownerId.isNotEmpty);

/// نصف القطر (كم) الذي تُعتبر المحطة ضمنه "قريبة منك".
final nearbyRadiusKmProvider = Provider<double>((ref) => 8.0);

/// تقسيم المحطات الظاهرة إلى قريبة (ضمن نصف القطر) وأبعد.
/// إن لم توجد أي محطة قريبة، تُعتبر أقرب ثلاث محطات هي "القريبة" احتياطياً،
/// فلا يبقى العميل بلا محطات إذا كانت منطقته خالية.
final partitionedStationsProvider =
    Provider<({List<Station> nearby, List<Station> farther})>((ref) {
  final list = ref.watch(visibleStationsProvider);
  final origin = ref.watch(userLocationProvider);
  final radius = ref.watch(nearbyRadiusKmProvider);

  double dist(Station s) => s.distanceKmFrom(origin.lat, origin.lng);

  final nearby = list.where((s) => dist(s) <= radius).toList();

  if (nearby.isEmpty && list.isNotEmpty) {
    final byDistance = [...list]..sort((a, b) => dist(a).compareTo(dist(b)));
    final nearSet = byDistance.take(3).toSet();
    // نُبقي الترتيب الذي اختاره العميل داخل القسمين (لا ترتيب المسافة).
    final near = list.where(nearSet.contains).toList();
    final far = list.where((s) => !nearSet.contains(s)).toList();
    return (nearby: near, farther: far);
  }

  final farther = list.where((s) => dist(s) > radius).toList();
  return (nearby: nearby, farther: farther);
});

/// منتجات محطة بعينها كما يراها العميل — المنشورة فقط (تُستثنى المسودات).
///
/// autoDispose: يُغلق المستمع حين لا تعرض أي شاشة منتجات هذه المحطة، فلا
/// تتراكم مستمعات كل محطة زارها العميل طوال الجلسة.
final stationProductsProvider =
    StreamProvider.autoDispose.family<List<Product>, String>((ref, stationId) {
  return ref.watch(stationRepositoryProvider).watchProducts(stationId).map(
        (products) => products.where((p) => p.published).toList(),
      );
});

/// تقييمات العميل الحالي لمحطة بعينها (كلها، لا آخر 20 تقييماً للمحطة).
final myStationReviewsProvider =
    StreamProvider.family<List<Review>, String>((ref, stationId) {
  final uid = ref.watch(authStateProvider).value;
  if (uid == null) return Stream.value(const []);
  return ref.watch(stationRepositoryProvider).watchReviewsBy(stationId, uid);
});

String reviewsLimitKey(String stationId) => 'reviews_$stationId';

/// آراء العملاء المعروضة في صفحة المحطة: تُجلب من الخادم 5 بـ5 كلما نزل
/// العميل لآخر الصفحة.
final stationReviewsPageProvider =
    StreamProvider.autoDispose.family<FetchedPage<Review>, String>(
        (ref, stationId) {
  final limit = ref.watch(fetchLimitProvider(reviewsLimitKey(stationId)));
  return ref
      .watch(stationRepositoryProvider)
      .watchReviews(stationId, limit: limit + 1)
      .map((all) => FetchedPage(all, limit));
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
    StreamProvider.autoDispose.family<Station?, String>((ref, stationId) {
  return ref.watch(stationRepositoryProvider).watchOne(stationId);
});

/// true حين تكون بيانات المحطة المعروضة من كاش الجهاز لأن الاتصال بالخادم
/// منقطع: تعرض صفحة المحطة والسلة تنبيهاً بأنها قد لا تكون محدّثة. عند عودة
/// الاتصال يصل التحديث من المستمع نفسه فتعود false تلقائياً.
final stationOfflineProvider =
    StreamProvider.autoDispose.family<bool, String>((ref, stationId) {
  return ref.watch(stationRepositoryProvider).watchStationFromCache(stationId);
});
