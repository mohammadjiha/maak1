import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../reports/application/reports_providers.dart';
import '../domain/product.dart';
import 'station_providers.dart';

/// كل منتجات محطة صاحب الحساب (منشورة ومسودات)، متابَعة لحظياً.
final ownerProductsProvider = StreamProvider<List<Product>>((ref) {
  final stationId = ref.watch(ownerStationIdProvider);
  if (stationId == null) return Stream.value(const []);
  return ref.watch(stationRepositoryProvider).watchProducts(stationId);
});

/// إجراءات إدارة المنتجات لصاحب المحطة: حفظ/حذف/نشر.
final productAdminProvider =
    AsyncNotifierProvider<ProductAdminController, void>(
  ProductAdminController.new,
);

class ProductAdminController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> _run(Future<void> Function(String stationId) action) async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      final stationId = ref.read(ownerStationIdProvider);
      if (stationId == null) {
        throw Exception('لا توجد محطة مرتبطة بحسابك بعد.');
      }
      await action(stationId);
    });
    state = result;
    return !result.hasError;
  }

  /// يحفظ منتجاً؛ [product.id] فارغ يعني إنشاء منتج جديد.
  Future<bool> save(Product product) => _run(
      (stationId) => ref.read(stationRepositoryProvider).saveProduct(stationId, product));

  Future<bool> delete(String productId) => _run((stationId) =>
      ref.read(stationRepositoryProvider).deleteProduct(stationId, productId));

  /// حذف عدة منتجات (التحديد المتعدد).
  Future<bool> deleteMany(Iterable<String> productIds) => _run((stationId) =>
      Future.wait([
        for (final id in productIds)
          ref.read(stationRepositoryProvider).deleteProduct(stationId, id),
      ]));

  /// نشر/إخفاء سريع من قائمة المنتجات.
  Future<bool> setPublished(Product product, bool published) =>
      save(product.copyWith(published: published));
}
