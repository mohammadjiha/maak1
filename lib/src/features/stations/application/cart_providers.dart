import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../domain/product.dart';
import 'station_providers.dart';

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

  /// يعتمد العميل بيانات المحطة الحالية لأصناف سلّته بعد أن عرضنا له ما
  /// تغيّر: السعر ورسوم الطابق الجديدة تصبح ما وافق عليه، والصنف المحذوف أو
  /// غير المتوفر يخرج من السلة. [current] منتجات المحطة المنشورة الآن.
  void acceptLatest(Iterable<Product> current) {
    final byId = {for (final p in current) p.id: p};
    state = [
      for (final line in state)
        if (byId[line.product.id]?.isAvailable ?? false)
          CartLine(product: byId[line.product.id]!, quantity: line.quantity),
    ];
  }
}

/// ما تغيّر في صنف بالسلة منذ أضافه العميل.
enum CartLineChange {
  none,

  /// غيّر صاحب المحطة السعر.
  price,

  /// غيّر صاحب المحطة التوصيل للطابق أو رسومه.
  floor,

  /// صار «غير متوفر».
  unavailable,

  /// حُذف المنتج أو أُخفي (مسودة).
  removed,
}

/// صنف في السلة مقروناً بالمنتج كما هو الآن في المحطة.
@immutable
class LiveCartLine {
  const LiveCartLine({
    required this.line,
    required this.current,
    required this.change,
  });

  /// ما أضافه العميل، بالسعر الذي وافق عليه.
  final CartLine line;

  /// المنتج الآن في المحطة؛ لقطة السلة نفسها إن حُذف المنتج أو لم تصل
  /// المنتجات بعد.
  final Product current;
  final CartLineChange change;

  int get quantity => line.quantity;

  /// يدخل الطلب (لم يُحذف ولم ينفد).
  bool get orderable =>
      change != CartLineChange.unavailable && change != CartLineChange.removed;

  /// مجموع الصنف بالسعر الحالي (صفر إن لم يعد يُطلب).
  double get total => orderable ? current.price * line.quantity : 0;
}

/// السلة كما يجب أن تُعرض الآن: كل صنف بالسعر الحالي في المحطة، مع ما تغيّر
/// منذ إضافته. هي مصدر كل ما تعرضه السلة وشريطها من أسعار ومجاميع، فلا
/// يرى العميل سعراً في بطاقة المنتج وآخر في السلة.
@immutable
class LiveCart {
  const LiveCart(this.lines);

  final List<LiveCartLine> lines;

  bool get isEmpty => lines.isEmpty;

  /// مجموع الأصناف التي تُطلب، بالأسعار الحالية.
  double get subtotal => lines.fold(0, (sum, l) => sum + l.total);

  /// عدد القطع التي تُطلب فعلاً (للحد الأدنى).
  int get count =>
      lines.where((l) => l.orderable).fold(0, (sum, l) => sum + l.quantity);

  /// المنتجات بقيمها الحالية للأصناف التي تُطلب (لحساب رسوم الطابق).
  Iterable<Product> get orderableProducts =>
      lines.where((l) => l.orderable).map((l) => l.current);

  /// تغيّر شيء يجب أن يراه العميل ويوافق عليه قبل الطلب.
  bool get hasChanges => lines.any((l) => l.change != CartLineChange.none);
}

final liveCartProvider =
    Provider.autoDispose.family<LiveCart, String>((ref, stationId) {
  final lines = ref.watch(cartProvider(stationId));
  if (lines.isEmpty) return const LiveCart([]);
  final products = ref.watch(stationProductsProvider(stationId)).value;
  // قبل وصول المنتجات (أو عند خطأ) نعرض لقطة السلة كما هي؛ فحص الإرسال
  // يقرأ الخادم على أي حال.
  if (products == null) {
    return LiveCart([
      for (final l in lines)
        LiveCartLine(line: l, current: l.product, change: CartLineChange.none),
    ]);
  }
  final byId = {for (final p in products) p.id: p};
  return LiveCart([
    for (final l in lines) _compare(l, byId[l.product.id]),
  ]);
});

LiveCartLine _compare(CartLine line, Product? now) {
  if (now == null) {
    return LiveCartLine(
        line: line, current: line.product, change: CartLineChange.removed);
  }
  final was = line.product;
  final change = !now.isAvailable
      ? CartLineChange.unavailable
      : now.price != was.price
          ? CartLineChange.price
          : (now.floorDeliveryAvailable != was.floorDeliveryAvailable ||
                  now.floorDeliveryFee != was.floorDeliveryFee)
              ? CartLineChange.floor
              : CartLineChange.none;
  return LiveCartLine(line: line, current: now, change: change);
}

/// مجموع السلة قبل رسوم التوصيل، بأسعار المحطة الحالية.
final cartTotalProvider =
    Provider.autoDispose.family<double, String>((ref, stationId) {
  return ref.watch(liveCartProvider(stationId)).subtotal;
});

final cartCountProvider = Provider.family<int, String>((ref, stationId) {
  return ref
      .watch(cartProvider(stationId))
      .fold<int>(0, (sum, line) => sum + line.quantity);
});
