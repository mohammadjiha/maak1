import 'product.dart';
import 'station.dart';

/// حدود الكمية والقيمة للطلب، بنفس تعريفات قواعد Firestore (التي تفرضها
/// مستقلّةً عن التطبيق).
///
/// المصطلحات:
/// - «وحدة» = وحدة البيع كما يعرضها المنتج (جالون، كرتونة، قارورة...)، لا
///   القوارير داخل الكرتونة.
/// - حدود المنتج: [Product.minQuantity] و[Product.maxQuantity] لكل طلب.
/// - حدود المحطة: مجموع الوحدات في الطلب (أدنى [Station.minOrderGallons] —
///   الاسم قديم ومعناه «أقل عدد وحدات» — وأقصى [Station.maxOrderUnits])،
///   ومجموع قيمة المنتجات قبل التوصيل (أدنى [Station.minOrderSubtotal]
///   وأقصى [Station.maxOrderSubtotal]).
/// - صفر في أي حد أقصى = بلا حد.
///
/// هذه ليست حدوداً لعدد الطلبات لكل عميل ولا لعدد الطلبات المفتوحة (تلك
/// يفرضها الخادم بحدود ثابتة)، ولا لعدد الأصناف المختلفة (حد تقني ثابت).

/// أقصى ما يقبله الخادم لحدود المنتج والمحطة (نفس validProductData و
/// validStationPublicData في القواعد).
const kMaxProductQuantityLimit = 500;
const kMaxStationUnitsLimit = 3000;
const kMaxStationSubtotalLimit = 10000.0;

/// سطر طلب لفحص الحدود: المنتج كما هو الآن في المحطة، والكمية المطلوبة.
typedef LimitLine = ({Product product, int quantity});

/// مخالفة واحدة لحدود الطلب، برسالة جاهزة للعميل.
class LimitViolation {
  const LimitViolation(this.message, {this.productId});

  /// المنتج المعني، أو null لحدود المحطة على الطلب كله.
  final String? productId;
  final String message;

  @override
  String toString() => message;
}

String _money(double v) => v.toStringAsFixed(2);

/// وصف حدود الكمية لمنتج («أقل كمية ٢ · أقصى ١٠»)، أو '' بلا حدود.
String productQuantityRule(Product p) {
  final parts = <String>[
    if (p.minQuantity > 1) 'أقل كمية ${p.minQuantity}',
    if (p.maxQuantity > 0) 'أقصى كمية ${p.maxQuantity}',
  ];
  return parts.join(' · ');
}

/// شروط المحطة على الطلب كله كسطور قصيرة (لعرضها قبل الإتمام).
List<String> stationOrderRules(Station s) => [
  if (s.minOrderGallons > 0) 'أقل طلب ${s.minOrderGallons} وحدات',
  if (s.maxOrderUnits > 0) 'أقصى طلب ${s.maxOrderUnits} وحدة',
  if (s.minOrderSubtotal > 0)
    'أقل قيمة للمنتجات ${_money(s.minOrderSubtotal)} د.أ',
  if (s.maxOrderSubtotal > 0)
    'أقصى قيمة للمنتجات ${_money(s.maxOrderSubtotal)} د.أ',
];

/// يفحص حدود كل منتج في الطلب.
List<LimitViolation> productLimitViolations(Iterable<LimitLine> lines) => [
  for (final l in lines)
    if (l.quantity < l.product.minQuantity)
      LimitViolation(
        'أقل كمية لـ«${l.product.name}» هي ${l.product.minQuantity}، '
        'وفي طلبك ${l.quantity}.',
        productId: l.product.id,
      )
    else if (l.product.maxQuantity > 0 && l.quantity > l.product.maxQuantity)
      LimitViolation(
        'أقصى كمية لـ«${l.product.name}» هي ${l.product.maxQuantity}، '
        'وفي طلبك ${l.quantity}.',
        productId: l.product.id,
      ),
];

/// يفحص حدود المحطة على الطلب كله (الوحدات وقيمة المنتجات قبل التوصيل).
List<LimitViolation> stationLimitViolations(
  Station s, {
  required int units,
  required double subtotal,
}) {
  // تقريب لأقرب فلس كي لا يرفض فرق فاصلة عائمة قيمة مساوية للحد.
  final sub = (subtotal * 1000).round() / 1000;
  return [
    if (s.minOrderGallons > 0 && units < s.minOrderGallons)
      LimitViolation(
        'الحد الأدنى للطلب من ${s.name} ${s.minOrderGallons} '
        'وحدات — أضف ${s.minOrderGallons - units} بعد.',
      ),
    if (s.maxOrderUnits > 0 && units > s.maxOrderUnits)
      LimitViolation(
        'أقصى طلب من ${s.name} ${s.maxOrderUnits} وحدة، وفي '
        'طلبك $units. قلّل ${units - s.maxOrderUnits}.',
      ),
    if (s.minOrderSubtotal > 0 && sub < s.minOrderSubtotal)
      LimitViolation(
        'أقل قيمة منتجات للطلب من ${s.name} '
        '${_money(s.minOrderSubtotal)} د.أ (قبل التوصيل)، وطلبك '
        '${_money(sub)} د.أ.',
      ),
    if (s.maxOrderSubtotal > 0 && sub > s.maxOrderSubtotal)
      LimitViolation(
        'أقصى قيمة منتجات للطلب من ${s.name} '
        '${_money(s.maxOrderSubtotal)} د.أ، وطلبك ${_money(sub)} د.أ.',
      ),
  ];
}

/// كل مخالفات الطلب: حدود المنتجات ثم حدود المحطة.
List<LimitViolation> orderLimitViolations(
  Station station,
  Iterable<LimitLine> lines,
) {
  final list = lines.toList();
  final units = list.fold<int>(0, (n, l) => n + l.quantity);
  final subtotal = list.fold<double>(
    0,
    (sum, l) => sum + l.product.price * l.quantity,
  );
  return [
    ...productLimitViolations(list),
    ...stationLimitViolations(station, units: units, subtotal: subtotal),
  ];
}

/// رسوم توصيل الطلب: رسوم المحطة، أو صفر حين يفعّل صاحبها «توصيل مجاني» لكل
/// أصناف الطلب. صنف واحد بلا التفعيل يُبقي الرسوم (نفس قواعد Firestore).
double orderDeliveryFee(Station station, Iterable<Product> products) =>
    products.isNotEmpty && products.every((p) => p.freeShipping)
        ? 0
        : station.deliveryFee;

/// يتحقق من حدود كمية المنتج كما يدخلها صاحب المحطة (null = رقم غير صالح).
/// [min] 1..500، و[max] 0 (بلا حد) أو بين [min] و500. يعيد رسالة الخطأ أو
/// null إن كانت صحيحة (نفس validProductData في القواعد).
String? productLimitsError(int? min, int? max) {
  if (min == null || max == null) return 'الكميات أرقام صحيحة بلا كسور.';
  if (min < 1) return 'أقل كمية لا تقل عن 1.';
  if (min > kMaxProductQuantityLimit) {
    return 'أقل كمية لا تتجاوز $kMaxProductQuantityLimit.';
  }
  if (max < 0) return 'أقصى كمية لا تكون سالبة.';
  if (max > kMaxProductQuantityLimit) {
    return 'أقصى كمية لا تتجاوز $kMaxProductQuantityLimit.';
  }
  if (max > 0 && max < min) return 'أقصى كمية أقل من أقل كمية.';
  return null;
}

/// الكمية التالية عند ضغط «+»: من صفر تبدأ بأقل كمية للمنتج (مع عرض القاعدة
/// بجانبها)، ولا تتجاوز أقصاه. null = لا زيادة ممكنة.
int? nextQuantityUp(Product p, int current, {int hardMax = 500}) {
  final cap = p.maxQuantity > 0 ? p.maxQuantity : hardMax;
  if (current >= cap) return null;
  if (current <= 0) return p.minQuantity.clamp(1, cap);
  return current + 1;
}

/// الكمية التالية عند ضغط «−»: تحت أقل كمية يُحذف الصنف (صفر).
int nextQuantityDown(Product p, int current) {
  if (current <= 0) return 0;
  final next = current - 1;
  return next < p.minQuantity ? 0 : next;
}

/// نتيجة ضغط «+» أو «−» على عدّاد منتج: الكمية الجديدة، أو null إن كانت
/// الزيادة ممنوعة (بلغ أقصى كمية للمنتج). [requested] = الحالية ± 1.
int? adjustQuantity(
  Product p,
  int current,
  int requested, {
  int hardMax = 500,
}) {
  if (requested > current) return nextQuantityUp(p, current, hardMax: hardMax);
  if (requested < current) return nextQuantityDown(p, current);
  return current;
}

/// رسالة بلوغ أقصى كمية لمنتج.
String maxQuantityMessage(Product p) => p.maxQuantity > 0
    ? 'أقصى كمية من «${p.name}» في الطلب الواحد ${p.maxQuantity}.'
    : 'بلغت أقصى كمية للصنف في الطلب الواحد.';
