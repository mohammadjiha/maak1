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
  'ينا', 'فبر', 'مار', 'أبر', 'مايو', 'يون',
  'يول', 'أغس', 'سبت', 'أكت', 'نوف', 'ديس',
];

/// عناوين نوافذ الذروة (كل ٤ ساعات).
const _peakLabels = ['١٢ص', '٤ص', '٨ص', '١٢م', '٤م', '٨م'];

double _pctChange(double current, double previous) {
  if (previous == 0) return current == 0 ? 0 : 100;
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

/// يحسب تقرير المحطة من قائمة الطلبات الخام للفترة المطلوبة.
///
/// [rating] من وثيقة المحطة، و[visits] من مصدر أحداث منفصل (قد يكون null).
StationReport buildStationReport({
  required List<Order> orders,
  required ReportPeriod period,
  double rating = 0,
  int? visits,
  DateTime? now,
}) {
  final end = now ?? DateTime.now();
  final start = end.subtract(period.window);
  final prevStart = end.subtract(period.window * 2);

  bool within(Order o, DateTime from, DateTime to) {
    final t = o.createdAt;
    return t != null && t.isAfter(from) && !t.isAfter(to);
  }

  final current = orders.where((o) => within(o, start, end)).toList();
  final previous = orders.where((o) => within(o, prevStart, start)).toList();

  double salesOf(List<Order> list) => list
      .where((o) => !_isCancelled(o))
      .fold<double>(0, (sum, o) => sum + o.total);

  int paidCount(List<Order> list) =>
      list.where((o) => !_isCancelled(o)).length;

  final totalSales = salesOf(current);
  final prevSales = salesOf(previous);
  final orderCount = current.length;
  final prevCount = previous.length;

  final paidNow = paidCount(current);
  final paidPrev = paidCount(previous);
  final avgOrder = paidNow == 0 ? 0.0 : totalSales / paidNow;
  final avgPrev = paidPrev == 0 ? 0.0 : prevSales / paidPrev;

  final conversion =
      (visits != null && visits > 0) ? orderCount / visits : null;

  return StationReport(
    period: period,
    totalSales: totalSales,
    salesChangePct: _pctChange(totalSales, prevSales),
    orderCount: orderCount,
    orderChangePct: _pctChange(orderCount.toDouble(), prevCount.toDouble()),
    avgOrder: avgOrder,
    avgOrderChangePct: _pctChange(avgOrder, avgPrev),
    rating: rating,
    visits: visits,
    conversionRate: conversion,
    salesTrend: _buildTrend(current, start, end, period),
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
    for (final e in entries.take(3))
      LabeledValue(label: e.key, value: e.value),
  ];
}

/// توزيع الطلبات على نوافذ اليوم (كل ٤ ساعات).
List<LabeledValue> _buildPeakHours(List<Order> orders) {
  final buckets = List<int>.filled(6, 0);
  for (final o in orders.where((o) => !_isCancelled(o))) {
    final h = o.createdAt?.hour ?? 0;
    buckets[(h ~/ 4).clamp(0, 5)]++;
  }
  return [
    for (var i = 0; i < 6; i++)
      LabeledValue(label: _peakLabels[i], value: buckets[i].toDouble()),
  ];
}

/// يقسّم النافذة الزمنية إلى شرائح متساوية ويجمع المبيعات في كل شريحة.
List<SalesPoint> _buildTrend(
  List<Order> orders,
  DateTime start,
  DateTime end,
  ReportPeriod period,
) {
  final buckets = switch (period) {
    ReportPeriod.day => 6,
    ReportPeriod.week => 7,
    ReportPeriod.month => 6,
    ReportPeriod.year => 12,
  };

  final totalMs = end.difference(start).inMilliseconds;
  final sliceMs = totalMs / buckets;
  final sums = List<double>.filled(buckets, 0);
  final labels = List<String>.filled(buckets, '');

  for (var i = 0; i < buckets; i++) {
    final sliceStart =
        start.add(Duration(milliseconds: (sliceMs * i).round()));
    labels[i] = _trendLabel(sliceStart, period);
  }

  for (final o in orders.where((o) => !_isCancelled(o))) {
    final t = o.createdAt;
    if (t == null) continue;
    final offset = t.difference(start).inMilliseconds;
    final idx = (offset / sliceMs).floor().clamp(0, buckets - 1);
    sums[idx] += o.total;
  }

  return [
    for (var i = 0; i < buckets; i++)
      SalesPoint(label: labels[i], value: sums[i]),
  ];
}

String _trendLabel(DateTime d, ReportPeriod period) => switch (period) {
      ReportPeriod.day => '${d.hour}',
      ReportPeriod.week => _weekdayShort[d.weekday] ?? '',
      ReportPeriod.month => '${d.day}/${d.month}',
      ReportPeriod.year => _monthShort[d.month - 1],
    };
