import '../../orders/domain/order.dart';
import '../domain/station_report.dart';

/// أسماء أيام الأسبوع المختصرة (DateTime.weekday: 1=الاثنين .. 7=الأحد).
const _weekdayShort = {
  1: 'إثن',
  2: 'ثلا',
  3: 'أرب',
  4: 'خمي',
  5: 'جمع',
  6: 'سبت',
  7: 'أحد',
};

const _monthShort = [
  'ينا',
  'فبر',
  'مار',
  'أبر',
  'مايو',
  'يون',
  'يول',
  'أغس',
  'سبت',
  'أكت',
  'نوف',
  'ديس',
];

/// عناوين نوافذ الذروة (كل ٤ ساعات).
const _peakLabels = ['١٢ص', '٤ص', '٨ص', '١٢م', '٤م', '٨م'];

/// نسبة التغيّر عن الفترة السابقة. null حين لا توجد قيمة سابقة يُقاس عليها
/// (فلا نعرض "+0.0%" أو "+100%" مضلِّلة لمحطة جديدة أو فترة بلا مبيعات).
double? _pctChange(double current, double previous) {
  if (previous == 0) return null;
  return (current - previous) / previous * 100;
}

bool _isCancelled(Order o) => o.status == OrderStatus.cancelled;

/// رفضته المحطة قبل قبوله (ألغته وهو «قيد المراجعة»)، تمييزاً عن إلغاء
/// العميل أو الإدارة أو الإلغاء التلقائي أو الإلغاء بعد القبول.
bool _isRejected(Order o) =>
    _isCancelled(o) &&
    o.cancelledByStation &&
    !o.statusHistory.any((e) => e.status == OrderStatus.preparing);
bool _isCompleted(Order o) => o.status == OrderStatus.delivered;
bool _isInProgress(Order o) =>
    o.status == OrderStatus.pending ||
    o.status == OrderStatus.preparing ||
    o.status == OrderStatus.ready ||
    o.status == OrderStatus.onTheWay ||
    o.status == OrderStatus.arrived;

/// فرق توقيت الأردن عن UTC. منذ أكتوبر ٢٠٢٢ يعتمد الأردن UTC+3 طوال السنة
/// (بلا توقيت صيفي/شتوي)، فالإزاحة الثابتة هي توقيت Asia/Amman بدقة لكل طلب
/// في التطبيق، ولا تعتمد على منطقة جهاز صاحب المحطة (مسافر أو جهاز بمنطقة
/// خاطئة كان يرى «اليوم» وأوقات الذروة منزاحة).
const kStationUtcOffset = Duration(hours: 3);

/// «ساعة الحائط» في عمّان للحظة [t]، كقيمة UTC (حساب الأيام والأشهر عليها
/// لا يتأثر بمنطقة الجهاز ولا بتوقيت صيفي).
DateTime stationWallTime(DateTime t) => t.toUtc().add(kStationUtcOffset);

/// وقت إنشاء الطلب بتوقيت المحطة (الخادم أولاً، ثم ساعة جهاز العميل للطلبات
/// القديمة؛ النص ISO يُقرأ UTC).
DateTime? _wallTime(Order o) {
  final t = o.createdAt;
  return t == null ? null : stationWallTime(t);
}

/// وقت تسليم الطلب بتوقيت المحطة: من سجل الحالة، وإلا وقت إنشائه (طلبات
/// قديمة بلا سجل). يُستعمل لنسب قيمة المُسلَّم ومتوسطه والأكثر مبيعاً.
DateTime? _deliveredWallTime(Order o) {
  final t = o.finishedAt;
  return t == null ? null : stationWallTime(t);
}

/// بداية الفترة الحالية بتقويم عمّان (تبدأ من منتصف الليل):
/// اليوم = منذ منتصف الليل، ٧ أيام = اليوم والأيام الستة قبله، ٣٠ يوماً =
/// اليوم والـ٢٩ قبله، ١٢ شهراً = منذ أول الشهر قبل ١١ شهراً. الفترات متحركة
/// (ليست أسبوعاً أو شهراً تقويمياً)، والواجهة تقول ذلك.
DateTime _periodStart(DateTime now, ReportPeriod period) => switch (period) {
  ReportPeriod.day => DateTime.utc(now.year, now.month, now.day),
  ReportPeriod.week => DateTime.utc(now.year, now.month, now.day - 6),
  ReportPeriod.month => DateTime.utc(now.year, now.month, now.day - 29),
  ReportPeriod.year => DateTime.utc(now.year, now.month - 11),
};

/// يرجع بالوقت فترة كاملة للوراء مع الحفاظ على ساعة الحائط (آمن مع التوقيت
/// الصيفي)، فتُقارن الفترة الحالية بنفس المدّة المنقضية من الفترة السابقة.
DateTime _shiftBack(DateTime d, ReportPeriod period) {
  final (years, days) = switch (period) {
    ReportPeriod.day => (0, 1),
    ReportPeriod.week => (0, 7),
    ReportPeriod.month => (0, 30),
    ReportPeriod.year => (1, 0),
  };
  return DateTime.utc(
    d.year - years,
    d.month,
    d.day - days,
    d.hour,
    d.minute,
    d.second,
    d.millisecond,
  );
}

/// يحسب تقرير المحطة من قائمة الطلبات الخام للفترة المطلوبة.
///
/// التعريفات (كما تعرضها الواجهة):
/// - قيمة المُسلَّم ومتوسطه والأكثر مبيعاً ومنحنى المبيعات تُنسب لوقت
///   **التسليم** بتوقيت عمّان؛ عدد الطلبات وحالاتها وأوقات الذروة لوقت
///   **الإنشاء**.
/// - «قيمة الطلبات المُسلَّمة» = مجموع Order.total للطلبات المُسلَّمة (منتجات +
///   توصيل + طابق − خصم). ليست تحصيلاً مؤكداً ولا صافي ربح ولا بعد العمولة.
/// - متوسط الطلب = تلك القيمة ÷ عدد الطلبات المُسلَّمة نفسها.
/// - عدد الطلبات = كل ما وصل للمحطة عدا الملغى والمرفوض.
/// - الأكثر مبيعاً = كميات الطلبات المُسلَّمة فقط، لكل معرّف منتج.
/// - أوقات الذروة = توزيع إنشاء الطلبات غير الملغاة على ساعات اليوم.
/// - المقارنة مع نفس المدّة المنقضية من الفترة السابقة (اليوم حتى الآن مقابل
///   الأمس حتى نفس الساعة).
///
/// [rating] من وثيقة المحطة (تقييم عام لكل الفترات)، و[visits] من مصدر
/// أحداث منفصل (قد يكون null).
StationReport buildStationReport({
  required List<Order> orders,
  required ReportPeriod period,
  double rating = 0,
  int ratingCount = 0,
  int? visits,
  DateTime? now,
}) {
  final end = stationWallTime(now ?? DateTime.now());
  final start = _periodStart(end, period);
  final prevStart = _shiftBack(start, period);
  final prevEnd = _shiftBack(end, period);

  bool inRange(DateTime? t, DateTime from, DateTime to) =>
      t != null && !t.isBefore(from) && !t.isAfter(to);
  List<Order> within(DateTime from, DateTime to) => [
    for (final o in orders)
      if (inRange(_wallTime(o), from, to)) o,
  ];
  List<Order> deliveredWithin(DateTime from, DateTime to) => [
    for (final o in orders)
      if (_isCompleted(o) && inRange(_deliveredWallTime(o), from, to)) o,
  ];

  final current = within(start, end);
  final previous = within(prevStart, prevEnd);
  final delivered = deliveredWithin(start, end);
  final deliveredBefore = deliveredWithin(prevStart, prevEnd);

  double salesOf(List<Order> list) =>
      list.fold<double>(0, (sum, o) => sum + o.total);
  int receivedCount(List<Order> list) =>
      list.where((o) => !_isCancelled(o)).length;

  final productSales = delivered.fold<double>(0, (sum, o) => sum + o.subtotal);
  final deliveryFees = delivered.fold<double>(
    0,
    (sum, o) => sum + o.deliveryFee + o.floorFee,
  );
  final discounts = delivered.fold<double>(0, (sum, o) => sum + o.discount);

  final totalSales = salesOf(delivered);
  final prevSales = salesOf(deliveredBefore);
  final orderCount = receivedCount(current);
  final prevCount = receivedCount(previous);

  final deliveredNow = delivered.length;
  final deliveredPrev = deliveredBefore.length;
  final avgOrder = deliveredNow == 0 ? 0.0 : totalSales / deliveredNow;
  final avgPrev = deliveredPrev == 0 ? 0.0 : prevSales / deliveredPrev;

  final conversion = (visits != null && visits > 0)
      ? orderCount / visits
      : null;

  return StationReport(
    period: period,
    totalSales: totalSales,
    productSales: productSales,
    deliveryFees: deliveryFees,
    discounts: discounts,
    salesChangePct: _pctChange(totalSales, prevSales),
    orderCount: orderCount,
    orderChangePct: _pctChange(orderCount.toDouble(), prevCount.toDouble()),
    avgOrder: avgOrder,
    avgOrderChangePct: _pctChange(avgOrder, avgPrev),
    rating: rating,
    ratingCount: ratingCount,
    visits: visits,
    conversionRate: conversion,
    salesTrend: _buildTrend(delivered, start, period),
    status: _buildStatus(current),
    topProducts: _buildTopProducts(delivered),
    peakHours: _buildPeakHours(current),
  );
}

/// كل طلب في خانة واحدة فقط: مكتمل، جارٍ، مرفوض (رفضته المحطة قبل
/// قبوله)، أو ملغى (أي إلغاء آخر). المجموع = عدد طلبات الفترة كلها.
StatusBreakdown _buildStatus(List<Order> orders) => StatusBreakdown(
  completed: orders.where(_isCompleted).length,
  inProgress: orders.where(_isInProgress).length,
  rejected: orders.where(_isRejected).length,
  cancelled: orders.where((o) => _isCancelled(o) && !_isRejected(o)).length,
);

/// أعلى ٣ منتجات بالكمية المُسلَّمة فعلاً (الجاري والملغى لا يدخلان).
///
/// التجميع بمعرّف المنتج لا باسمه: منتجان بنفس الاسم يبقيان منفصلين، وتغيير
/// الاسم لا يقسم المنتج. الاسم المعروض = اسمه في أحدث طلب (لقطة الطلب تبقى
/// حتى لو حُذف المنتج لاحقاً).
List<LabeledValue> _buildTopProducts(List<Order> orders) {
  final totals = <String, double>{};
  final names = <String, ({String name, DateTime at})>{};
  for (final o in orders.where(_isCompleted)) {
    final at = o.finishedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    for (final item in o.items) {
      final key = item.productId.isNotEmpty ? item.productId : item.name;
      totals[key] = (totals[key] ?? 0) + item.quantity;
      final seen = names[key];
      if (seen == null || at.isAfter(seen.at)) {
        names[key] = (name: item.name, at: at);
      }
    }
  }
  final entries = totals.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return [
    for (final e in entries.take(3))
      LabeledValue(label: names[e.key]?.name ?? e.key, value: e.value),
  ];
}

/// توزيع إنشاء الطلبات غير الملغاة على نوافذ اليوم (كل ٤ ساعات، [0,4) ...)
/// بتوقيت عمّان: نشاط طلب العملاء، لا أوقات التسليم ولا الإيراد.
List<LabeledValue> _buildPeakHours(List<Order> orders) {
  final buckets = List<int>.filled(6, 0);
  for (final o in orders.where((o) => !_isCancelled(o))) {
    final h = _wallTime(o)?.hour;
    if (h == null) continue;
    buckets[(h ~/ 4).clamp(0, 5)]++;
  }
  return [
    for (var i = 0; i < 6; i++)
      LabeledValue(label: _peakLabels[i], value: buckets[i].toDouble()),
  ];
}

/// بدايات شرائح منحنى النمو بتقويم عمّان.
List<DateTime> _trendStarts(DateTime start, ReportPeriod period) =>
    switch (period) {
      // ٦ نوافذ من ٤ ساعات منذ منتصف الليل.
      ReportPeriod.day => [
        for (var i = 0; i < 6; i++)
          DateTime.utc(start.year, start.month, start.day, i * 4),
      ],
      ReportPeriod.week => [
        for (var i = 0; i < 7; i++)
          DateTime.utc(start.year, start.month, start.day + i),
      ],
      // ٦ شرائح من ٥ أيام.
      ReportPeriod.month => [
        for (var i = 0; i < 6; i++)
          DateTime.utc(start.year, start.month, start.day + i * 5),
      ],
      ReportPeriod.year => [
        for (var i = 0; i < 12; i++) DateTime.utc(start.year, start.month + i),
      ],
    };

/// يجمع مبيعات الطلبات المُسلَّمة في شرائح الفترة.
List<SalesPoint> _buildTrend(
  List<Order> orders,
  DateTime start,
  ReportPeriod period,
) {
  final starts = _trendStarts(start, period);
  final sums = List<double>.filled(starts.length, 0);

  for (final o in orders.where(_isCompleted)) {
    final t = _deliveredWallTime(o);
    if (t == null) continue;
    final idx = starts.lastIndexWhere((s) => !t.isBefore(s));
    if (idx >= 0) sums[idx] += o.total;
  }

  return [
    for (var i = 0; i < starts.length; i++)
      SalesPoint(label: _trendLabel(starts[i], period), value: sums[i]),
  ];
}

String _trendLabel(DateTime d, ReportPeriod period) => switch (period) {
  ReportPeriod.day => _peakLabels[d.hour ~/ 4],
  ReportPeriod.week => _weekdayShort[d.weekday] ?? '',
  ReportPeriod.month => '${d.day}/${d.month}',
  ReportPeriod.year => _monthShort[d.month - 1],
};
