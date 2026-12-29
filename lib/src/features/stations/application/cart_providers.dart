import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../domain/product.dart';

@immutable
class CartLine {
  const CartLine({required this.product, required this.quantity});

  final Product product;
  final int quantity;

  double get total => product.price * quantity;
}

/// أقصى عدد أصناف مختلفة في طلب واحد. قواعد Firestore تطابق سعر كل صنف مع
/// منتج المحطة، ولتقييمها حد ثابت، فتقبل حتى هذا العدد (maxOrderLines).
const kMaxOrderLines = 6;

/// أقصى كمية للصنف الواحد في الطلب (نفس حد القواعد).
const kMaxLineQuantity = 500;

/// رسالة تجاوز عدد الأصناف، للسلة وتعديل الطلب.
const kMaxOrderLinesMessage =
    'الطلب الواحد يتّسع لـ $kMaxOrderLines أصناف مختلفة. أكمل هذا الطلب ثم '
    'اطلب الباقي بطلب ثانٍ.';

/// سلة محطة واحدة. الطلب لا يخلط بين محطتين، فالسلة مفتاحها معرّف المحطة.
final cartProvider =
    NotifierProvider.family<CartNotifier, List<CartLine>, String>(
  CartNotifier.new,
);

class CartNotifier extends Notifier<List<CartLine>> {
  CartNotifier(this.stationId);

  final String stationId;

  @override
  List<CartLine> build() {
    // السلة لصاحبها: تبديل الحساب على نفس الجهاز يبدأ بسلة فارغة.
    ref.watch(authStateProvider.select((user) => user.value));
    return const [];
  }

  /// يضبط كمية [product]. يعيد false دون تغيير إن كان صنفاً جديداً والسلة
  /// بلغت [kMaxOrderLines] صنفاً.
  bool setQuantity(Product product, int quantity) {
    quantity = quantity.clamp(0, kMaxLineQuantity);
    final isNew = state.every((line) => line.product.id != product.id);
    if (quantity > 0 && isNew && state.length >= kMaxOrderLines) return false;
    final next = [
      for (final line in state)
        if (line.product.id != product.id) line,
      if (quantity > 0) CartLine(product: product, quantity: quantity),
    ];
    // نحافظ على ترتيب ثابت حتى لا تقفز البطاقات عند التعديل.
    next.sort((a, b) => a.product.id.compareTo(b.product.id));
    state = next;
    return true;
  }

  int quantityOf(String productId) {
    for (final line in state) {
      if (line.product.id == productId) return line.quantity;
    }
    return 0;
  }

  void clear() => state = const [];
}

/// مجموع السلة قبل رسوم التوصيل.
final cartTotalProvider = Provider.family<double, String>((ref, stationId) {
  return ref
      .watch(cartProvider(stationId))
      .fold<double>(0, (sum, line) => sum + line.total);
});

final cartCountProvider = Provider.family<int, String>((ref, stationId) {
  return ref
      .watch(cartProvider(stationId))
      .fold<int>(0, (sum, line) => sum + line.quantity);
});
