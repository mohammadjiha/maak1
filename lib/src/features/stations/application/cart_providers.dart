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

  void setQuantity(Product product, int quantity) {
    final next = [
      for (final line in state)
        if (line.product.id != product.id) line,
      if (quantity > 0) CartLine(product: product, quantity: quantity),
    ];
    // نحافظ على ترتيب ثابت حتى لا تقفز البطاقات عند التعديل.
    next.sort((a, b) => a.product.id.compareTo(b.product.id));
    state = next;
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
