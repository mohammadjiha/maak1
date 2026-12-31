import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/application/auth_providers.dart';
import '../../onboarding/application/onboarding_providers.dart';
import '../domain/product.dart';
import '../domain/station.dart';
import '../domain/order_limits.dart';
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

/// سلال العميل كلها: لكل محطة سلة مستقلة مفتاحها معرّف المحطة، ولا تخلط
/// سلة محطة بأخرى. تُحفظ على الجهاز لكل حساب على حدة (مفتاح التخزين يحمل
/// uid)، فتبقى بعد إغلاق التطبيق، ولا يرى حساب آخر على نفس الجهاز شيئاً منها.
///
/// السلة لا تتزامن بين أجهزة العميل: هي اختيار مؤقت قبل الطلب، والسعر
/// والتوفر يُفحصان من الخادم لحظة الإرسال على أي حال.
final stationCartsProvider =
    NotifierProvider<StationCartsNotifier, Map<String, List<CartLine>>>(
  StationCartsNotifier.new,
);

/// نسخة صيغة التخزين؛ تغييرها يتجاهل المحفوظ القديم بدل قراءته خطأً.
const kCartsStorageVersion = 1;

/// مفتاح سلال الحساب [uid] على الجهاز.
String cartsStorageKey(String uid) => 'carts_v${kCartsStorageVersion}_$uid';

class StationCartsNotifier extends Notifier<Map<String, List<CartLine>>> {
  String? _uid;

  /// سجلات محفوظة لم نستطع نسبتها لمحطة بثقة فلم نحمّلها (للتشخيص).
  final List<String> skippedRecords = [];

  SharedPreferences? get _prefs {
    try {
      return ref.read(sharedPreferencesProvider);
    } catch (_) {
      // بلا تخزين مهيّأ (بعض الاختبارات): السلة في الذاكرة فقط.
      return null;
    }
  }

  @override
  Map<String, List<CartLine>> build() {
    // السلة لصاحبها: تبديل الحساب على نفس الجهاز يحمّل سلال الحساب الجديد.
    _uid = ref.watch(authStateProvider.select((user) => user.value));
    skippedRecords.clear();
    final uid = _uid;
    if (uid == null) return const {};
    final raw = _prefs?.getString(cartsStorageKey(uid));
    if (raw == null || raw.isEmpty) return const {};
    return decodeCarts(raw, skipped: skippedRecords);
  }

  /// سطور سلة [stationId] (قائمة فارغة إن لم تكن لها سلة).
  List<CartLine> linesOf(String stationId) => state[stationId] ?? const [];

  /// يستبدل سطور سلة محطة واحدة، ولا يلمس سلال المحطات الأخرى.
  void setLines(String stationId, List<CartLine> lines) {
    final next = {...state};
    if (lines.isEmpty) {
      next.remove(stationId);
    } else {
      next[stationId] = List.unmodifiable(lines);
    }
    state = Map.unmodifiable(next);
    _persist();
  }

  /// بعد نجاح طلب [stationId]: يطرح الكميات التي أُرسلت فعلاً فقط. ما أضافه
  /// العميل للسلة أثناء الإرسال يبقى، وسلال المحطات الأخرى لا تتغيّر.
  void removePurchased(String stationId, Map<String, int> submitted) {
    final current = linesOf(stationId);
    final next = <CartLine>[
      for (final line in current)
        if (line.quantity - (submitted[line.product.id] ?? 0) > 0)
          CartLine(
            product: line.product,
            quantity: line.quantity - (submitted[line.product.id] ?? 0),
          ),
    ];
    setLines(stationId, next);
  }

  void _persist() {
    final uid = _uid;
    final prefs = _prefs;
    if (uid == null || prefs == null) return;
    if (state.isEmpty) {
      prefs.remove(cartsStorageKey(uid));
    } else {
      prefs.setString(cartsStorageKey(uid), encodeCarts(state));
    }
  }
}

/// يحوّل السلال لنص JSON للتخزين. كل سطر يحمل معرّف محطته ومنتجه صراحة.
String encodeCarts(Map<String, List<CartLine>> carts) => jsonEncode({
      'v': kCartsStorageVersion,
      'carts': {
        for (final entry in carts.entries)
          entry.key: [
            for (final line in entry.value)
              {
                'stationId': entry.key,
                'productId': line.product.id,
                'quantity': line.quantity,
                // لقطة المنتج كما وافق عليه العميل (للمقارنة بالسعر الحالي).
                'product': line.product.toMap(),
              },
          ],
      },
    });

/// يقرأ السلال المحفوظة. سطر بلا معرّف محطة ومنتج صريحين، أو معرّف محطته
/// يخالف سلّته، أو كميته غير صحيحة، لا يُحمَّل ولا يُنسب لمحطة بالتخمين:
/// يُسجَّل في [skipped].
Map<String, List<CartLine>> decodeCarts(String raw, {List<String>? skipped}) {
  try {
    final data = jsonDecode(raw);
    if (data is! Map || data['v'] != kCartsStorageVersion) return const {};
    final carts = data['carts'];
    if (carts is! Map) return const {};
    final out = <String, List<CartLine>>{};
    for (final entry in carts.entries) {
      final stationId = entry.key;
      final lines = entry.value;
      if (stationId is! String || stationId.isEmpty || lines is! List) {
        skipped?.add('$stationId');
        continue;
      }
      final seen = <String>{};
      final parsed = <CartLine>[];
      for (final item in lines) {
        if (item is! Map ||
            item['stationId'] != stationId ||
            item['productId'] is! String ||
            (item['productId'] as String).isEmpty ||
            item['quantity'] is! int ||
            item['product'] is! Map) {
          skipped?.add('$stationId/${item is Map ? item['productId'] : '?'}');
          continue;
        }
        final productId = item['productId'] as String;
        final quantity = (item['quantity'] as int).clamp(0, kMaxLineQuantity);
        if (quantity <= 0 || !seen.add(productId)) continue;
        parsed.add(CartLine(
          product: Product.fromMap(
              productId, Map<String, dynamic>.from(item['product'] as Map)),
          quantity: quantity,
        ));
      }
      if (parsed.isEmpty) continue;
      parsed.sort((a, b) => a.product.id.compareTo(b.product.id));
      out[stationId] = List.unmodifiable(
          parsed.length > kMaxOrderLines ? parsed.sublist(0, kMaxOrderLines) : parsed);
    }
    return Map.unmodifiable(out);
  } catch (_) {
    skipped?.add('corrupt');
    return const {};
  }
}

/// سلة محطة واحدة: واجهة على [stationCartsProvider] مقصورة على [stationId].
final cartProvider =
    NotifierProvider.family<CartNotifier, List<CartLine>, String>(
  CartNotifier.new,
);

class CartNotifier extends Notifier<List<CartLine>> {
  CartNotifier(this.stationId);

  final String stationId;

  @override
  List<CartLine> build() => ref.watch(
      stationCartsProvider.select((carts) => carts[stationId] ?? const []));

  StationCartsNotifier get _all => ref.read(stationCartsProvider.notifier);

  /// يضبط كمية [product]. يعيد false دون تغيير إن كان صنفاً جديداً والسلة
  /// بلغت [kMaxOrderLines] صنفاً.
  bool setQuantity(Product product, int quantity) {
    quantity = quantity.clamp(0, kMaxLineQuantity);
    final lines = _all.linesOf(stationId);
    final isNew = lines.every((line) => line.product.id != product.id);
    if (quantity > 0 && isNew && lines.length >= kMaxOrderLines) return false;
    final next = [
      for (final line in lines)
        if (line.product.id != product.id) line,
      if (quantity > 0) CartLine(product: product, quantity: quantity),
    ];
    // نحافظ على ترتيب ثابت حتى لا تقفز البطاقات عند التعديل.
    next.sort((a, b) => a.product.id.compareTo(b.product.id));
    _all.setLines(stationId, next);
    return true;
  }

  int quantityOf(String productId) {
    for (final line in _all.linesOf(stationId)) {
      if (line.product.id == productId) return line.quantity;
    }
    return 0;
  }

  /// يفرّغ سلة هذه المحطة وحدها.
  void clear() => _all.setLines(stationId, const []);

  /// يطرح ما أُرسل في طلب ناجح فقط (انظر [StationCartsNotifier.removePurchased]).
  void removePurchased(Map<String, int> submitted) =>
      _all.removePurchased(stationId, submitted);

  /// يعتمد العميل بيانات المحطة الحالية لأصناف سلّته بعد أن عرضنا له ما
  /// تغيّر: السعر ورسوم الطابق الجديدة تصبح ما وافق عليه، والصنف المحذوف أو
  /// غير المتوفر يخرج من السلة. [current] منتجات المحطة المنشورة الآن.
  void acceptLatest(Iterable<Product> current) {
    final byId = {for (final p in current) p.id: p};
    _all.setLines(stationId, [
      for (final line in _all.linesOf(stationId))
        if (byId[line.product.id]?.isAvailable ?? false)
          CartLine(product: byId[line.product.id]!, quantity: line.quantity),
    ]);
  }
}

/// ما تغيّر في صنف بالسلة منذ أضافه العميل.
enum CartLineChange {
  none,

  /// غيّر صاحب المحطة السعر.
  price,

  /// غيّر صاحب المحطة التوصيل للطابق أو رسومه.
  floor,

  /// فعّل صاحب المحطة «توصيل مجاني» للمنتج أو أوقفه.
  delivery,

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

  /// مخالفات حدود الطلب بقيم المحطة والمنتجات الحالية (لا لقطة السلة): إن
  /// غيّر صاحب المحطة حدود منتج في السلة يرى العميل القاعدة ويصحّح الكمية
  /// بنفسه قبل الإتمام، ولا نغيّر كميته تلقائياً.
  List<LimitViolation> limitViolations(Station station) =>
      orderLimitViolations(station, [
        for (final l in lines)
          if (l.orderable) (product: l.current, quantity: l.quantity),
      ]);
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
              : now.freeShipping != was.freeShipping
                  ? CartLineChange.delivery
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

/// ملخّص كل سلال العميل للشاشة «سلتي» وشارة السلة. للعرض فقط: لا يوجد طلب
/// يجمع محطتين، وكل محطة تُطلب وحدها.
@immutable
class CartsOverview {
  const CartsOverview(this.stationIds, this.totalQuantity);

  /// المحطات التي لها سلة غير فارغة، بترتيب ثابت.
  final List<String> stationIds;

  /// مجموع القطع في كل السلال. هذا هو تعريف شارة السلة في كل التطبيق،
  /// ونفس عدّ شريط سلة المحطة.
  final int totalQuantity;

  bool get isEmpty => stationIds.isEmpty;
}

final cartsOverviewProvider = Provider<CartsOverview>((ref) {
  final carts = ref.watch(stationCartsProvider);
  final ids = carts.keys.where((id) => carts[id]!.isNotEmpty).toList()..sort();
  var total = 0;
  for (final id in ids) {
    for (final line in carts[id]!) {
      total += line.quantity;
    }
  }
  return CartsOverview(ids, total);
});
