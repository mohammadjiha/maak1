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
bool _isCompleted(Order o) => o.status == OrderStatus.delivered;
bool _isInProgress(Order o) =>
    o.status == OrderStatus.pending ||
    o.status == OrderStatus.preparing ||
    o.status == OrderStatus.ready ||
    o.status == OrderStatus.onTheWay ||
    o.status == OrderStatus.arrived;

/// وقت إنشاء الطلب بتوقيت الجهاز: الطلبات المخزّنة كنص ISO تُقرأ UTC، فبدون
/// التحويل تنزاح الساعات (أوقات الذروة، حدود "اليوم") بفارق المنطقة الزمنية.
DateTime? _localTime(Order o) => o.createdAt?.toLocal();

/// بداية الفترة الحالية بالتقويم المحلي (تبدأ من منتصف الليل):
/// اليوم = منذ منتصف الليل، الأسبوع = آخر ٧ أيام، الشهر = آخر ٣٠ يوماً،
/// السنة = آخر ١٢ شهراً تقويمياً.
DateTime _periodStart(DateTime now, ReportPeriod period) => switch (period) {
  ReportPeriod.day => DateTime(now.year, now.month, now.day),
  ReportPeriod.week => DateTime(now.year, now.month, now.day - 6),
  ReportPeriod.month => DateTime(now.year, now.month, now.day - 29),
  ReportPeriod.year => DateTime(now.year, now.month - 11),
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
  return DateTime(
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
/// - المبيعات ومتوسط الطلب من الطلبات المُسلَّمة فقط (الجارية قد تُلغى).
/// - عدد الطلبات = كل ما استلمته المحطة عدا الملغى.
/// - المقارنة مع نفس المدّة المنقضية من الفترة السابقة (اليوم حتى الآن مقابل
///   الأمس حتى نفس الساعة).
///
/// [rating] من وثيقة المحطة، و[visits] من مصدر أحداث منفصل (قد يكون null).
StationReport buildStationReport({
  required List<Order> orders,
  required ReportPeriod period,
  double rating = 0,
  int ratingCount = 0,
  int? visits,
  DateTime? now,
}) {
  final end = (now ?? DateTime.now()).toLocal();
  final start = _periodStart(end, period);
  final prevStart = _shiftBack(start, period);
  final prevEnd = _shiftBack(end, period);

  List<Order> within(DateTime from, DateTime to) => [
    for (final o in orders)
      if (_localTime(o) case final t? when !t.isBefore(from) && !t.isAfter(to))
        o,
  ];

  final current = within(start, end);
  final previous = within(prevStart, prevEnd);

  double salesOf(List<Order> list) =>
      list.where(_isCompleted).fold<double>(0, (sum, o) => sum + o.total);
  int deliveredCount(List<Order> list) => list.where(_isCompleted).length;
  int receivedCount(List<Order> list) =>
      list.where((o) => !_isCancelled(o)).length;

  final totalSales = salesOf(current);
  final prevSales = salesOf(previous);
  final orderCount = receivedCount(current);
  final prevCount = receivedCount(previous);

  final deliveredNow = deliveredCount(current);
  final deliveredPrev = deliveredCount(previous);
  final avgOrder = deliveredNow == 0 ? 0.0 : totalSales / deliveredNow;
  final avgPrev = deliveredPrev == 0 ? 0.0 : prevSales / deliveredPrev;

  final conversion = (visits != null && visits > 0)
      ? orderCount / visits
      : null;

  return StationReport(
    period: period,
    totalSales: totalSales,
    salesChangePct: _pctChange(totalSales, prevSales),
    orderCount: orderCount,
    orderChangePct: _pctChange(orderCount.toDouble(), prevCount.toDouble()),
    avgOrder: avgOrder,
    avgOrderChangePct: _pctChange(avgOrder, avgPrev),
    rating: rating,
    ratingCount: ratingCount,
    visits: visits,
    conversionRate: conversion,
    salesTrend: _buildTrend(current, start, period),
    status: _buildStatus(current),
    topProducts: _buildTopProducts(current),
    peakHours: _buildPeakHours(current),
  );
}

StatusBreakdown _buildStatus(List<Order> orders) => StatusBreakdown(
  completed: orders.where(_isCompleted).length,
  inProgress: orders.where(_isInProgress).length,
  cancelled: orders.where(_isCancelled).length,
);

/// أعلى ٣ منتجات بحسب الكمية المباعة (يستثني الملغى).
List<LabeledValue> _buildTopProducts(List<Order> orders) {
  final totals = <String, double>{};
  for (final o in orders.where((o) => !_isCancelled(o))) {
    for (final item in o.items) {
      totals[item.name] = (totals[item.name] ?? 0) + item.quantity;
    }
  }
  final entries = totals.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return [
    for (final e in entries.take(3)) LabeledValue(label: e.key, value: e.value),
  ];
}

/// توزيع الطلبات على نوافذ اليوم (كل ٤ ساعات) بالتوقيت المحلي.
List<LabeledValue> _buildPeakHours(List<Order> orders) {
  final buckets = List<int>.filled(6, 0);
  for (final o in orders.where((o) => !_isCancelled(o))) {
    final h = _localTime(o)?.hour;
    if (h == null) continue;
    buckets[(h ~/ 4).clamp(0, 5)]++;
  }
  return [
    for (var i = 0; i < 6; i++)
      LabeledValue(label: _peakLabels[i], value: buckets[i].toDouble()),
  ];
}

/// بدايات شرائح منحنى النمو بالتقويم المحلي.
List<DateTime> _trendStarts(DateTime start, ReportPeriod period) =>
    switch (period) {
      // ٦ نوافذ من ٤ ساعات منذ منتصف الليل.
      ReportPeriod.day => [
        for (var i = 0; i < 6; i++)
          DateTime(start.year, start.month, start.day, i * 4),
      ],
      ReportPeriod.week => [
        for (var i = 0; i < 7; i++)
          DateTime(start.year, start.month, start.day + i),
      ],
      // ٦ شرائح من ٥ أيام.
      ReportPeriod.month => [
        for (var i = 0; i < 6; i++)
          DateTime(start.year, start.month, start.day + i * 5),
      ],
      ReportPeriod.year => [
        for (var i = 0; i < 12; i++) DateTime(start.year, start.month + i),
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
    final t = _localTime(o);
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
