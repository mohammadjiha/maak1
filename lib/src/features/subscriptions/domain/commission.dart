import '../../orders/domain/order.dart';

/// نسبة العمولة الافتراضية للمنصّة حين لا نسبة للمحطة ولا للمنصّة.
const kDefaultCommissionRate = 0.10;

/// النسبة الفعلية لمحطة: نسبتها الخاصة (stations/{id}.commissionRate، كسر
/// عشري) إن كانت أكبر من صفر، وإلا نسبة المنصّة (config/platform.commissionRate،
/// نسبة مئوية)، وإلا ١٠٪. نفس قاعدة دالة الخادم snapshotCommission ولوحة الويب،
/// فيرى المشرف وصاحب المحطة نفس الرقم.
double resolveCommissionRate(Object? stationRate, Object? platformPercent) {
  if (stationRate is num &&
      stationRate.isFinite &&
      stationRate > 0 &&
      stationRate <= 1) {
    return stationRate.toDouble();
  }
  if (platformPercent is num &&
      platformPercent.isFinite &&
      platformPercent > 0 &&
      platformPercent <= 100) {
    return platformPercent.toDouble() / 100;
  }
  return kDefaultCommissionRate;
}

/// عمولة طلب موصَّل: لقطة الخادم وقت التسليم إن وُجدت (لا يغيّرها تعديل
/// النسبة لاحقاً)، وإلا — لطلب سُلّم قبل اللقطة — إجماليه × النسبة الحالية.
double orderCommission(Order o, double currentRate) =>
    o.commissionAmount ?? o.total * currentRate;

/// مبيعات ومجموع عمولة طلبات المحطة الموصَّلة غير التجريبية. تمرير كل طلبات
/// المحطة (لا عيّنة منها) شرط لصحة الرقم.
({double sales, double commission, int orders}) deliveredCommission(
  Iterable<Order> orders,
  double currentRate,
) {
  var sales = 0.0;
  var commission = 0.0;
  var count = 0;
  for (final o in orders) {
    if (o.status != OrderStatus.delivered || o.isTest) continue;
    sales += o.total;
    commission += orderCommission(o, currentRate);
    count++;
  }
  return (sales: sales, commission: commission, orders: count);
}

/// الدين = العمولة − التسويات المحصّلة، بحد أدنى صفر.
double commissionDebt(double commission, double collected) {
  final d = commission - collected;
  return d > 0 ? d : 0;
}
