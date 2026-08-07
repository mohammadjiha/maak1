import 'package:flutter/foundation.dart';

/// الفترة الزمنية المختارة للتقرير.
enum ReportPeriod {
  day('اليوم'),
  week('الأسبوع'),
  month('الشهر'),
  year('السنة');

  const ReportPeriod(this.label);

  final String label;

  /// طول النافذة الزمنية للفترة.
  Duration get window => switch (this) {
        ReportPeriod.day => const Duration(days: 1),
        ReportPeriod.week => const Duration(days: 7),
        ReportPeriod.month => const Duration(days: 30),
        ReportPeriod.year => const Duration(days: 365),
      };

  static ReportPeriod fromId(String? id) =>
      values.firstWhere((p) => p.name == id, orElse: () => ReportPeriod.month);
}

/// نقطة على منحنى نمو المبيعات.
@immutable
class SalesPoint {
  const SalesPoint({required this.label, required this.value});
  final String label;
  final double value;

  Map<String, dynamic> toMap() => {'label': label, 'value': value};
  factory SalesPoint.fromMap(Map<String, dynamic> m) => SalesPoint(
        label: m['label'] as String? ?? '',
        value: (m['value'] as num?)?.toDouble() ?? 0,
      );
}

/// عمود في مخطط (الأكثر مبيعاً / أوقات الذروة).
@immutable
class LabeledValue {
  const LabeledValue({required this.label, required this.value});
  final String label;
  final double value;

  Map<String, dynamic> toMap() => {'label': label, 'value': value};
  factory LabeledValue.fromMap(Map<String, dynamic> m) => LabeledValue(
        label: m['label'] as String? ?? '',
        value: (m['value'] as num?)?.toDouble() ?? 0,
      );
}

/// توزيع حالات الطلبات.
@immutable
class StatusBreakdown {
  const StatusBreakdown({
    this.completed = 0,
    this.inProgress = 0,
    this.cancelled = 0,
  });

  final int completed;
  final int inProgress;
  final int cancelled;

  int get total => completed + inProgress + cancelled;

  double _pct(int v) => total == 0 ? 0 : v / total;
  double get completedPct => _pct(completed);
  double get inProgressPct => _pct(inProgress);
  double get cancelledPct => _pct(cancelled);

  Map<String, dynamic> toMap() => {
        'completed': completed,
        'inProgress': inProgress,
        'cancelled': cancelled,
      };

  factory StatusBreakdown.fromMap(Map<String, dynamic> m) => StatusBreakdown(
        completed: (m['completed'] as num?)?.toInt() ?? 0,
        inProgress: (m['inProgress'] as num?)?.toInt() ?? 0,
        cancelled: (m['cancelled'] as num?)?.toInt() ?? 0,
      );
}

/// تقرير محطة كامل لفترة محدّدة — يُحسب من الطلبات ويُخزَّن على الجهاز كاش.
@immutable
class StationReport {
  const StationReport({
    required this.period,
    required this.totalSales,
    required this.salesChangePct,
    required this.orderCount,
    required this.orderChangePct,
    required this.avgOrder,
    required this.avgOrderChangePct,
    required this.rating,
    this.visits,
    this.conversionRate,
    this.salesTrend = const [],
    this.status = const StatusBreakdown(),
    this.topProducts = const [],
    this.peakHours = const [],
  });

  final ReportPeriod period;
  final double totalSales;

  /// نسبة تغيّر المبيعات عن الفترة السابقة المماثلة (٪).
  final double salesChangePct;
  final int orderCount;
  final double orderChangePct;
  final double avgOrder;
  final double avgOrderChangePct;

  /// متوسط تقييم المحطة (من ٥).
  final double rating;

  /// زيارات المتجر — تحتاج مصدر أحداث منفصل، لذلك قد تكون غير متاحة.
  final int? visits;

  /// معدل التحويل = الطلبات ÷ الزيارات. null إذا لم تتوفّر الزيارات.
  final double? conversionRate;

  final List<SalesPoint> salesTrend;
  final StatusBreakdown status;
  final List<LabeledValue> topProducts;
  final List<LabeledValue> peakHours;

  static const empty = StationReport(
    period: ReportPeriod.month,
    totalSales: 0,
    salesChangePct: 0,
    orderCount: 0,
    orderChangePct: 0,
    avgOrder: 0,
    avgOrderChangePct: 0,
    rating: 0,
  );

  Map<String, dynamic> toMap() => {
        'period': period.name,
        'totalSales': totalSales,
        'salesChangePct': salesChangePct,
        'orderCount': orderCount,
        'orderChangePct': orderChangePct,
        'avgOrder': avgOrder,
        'avgOrderChangePct': avgOrderChangePct,
        'rating': rating,
        if (visits != null) 'visits': visits,
        if (conversionRate != null) 'conversionRate': conversionRate,
        'salesTrend': salesTrend.map((p) => p.toMap()).toList(),
        'status': status.toMap(),
        'topProducts': topProducts.map((p) => p.toMap()).toList(),
        'peakHours': peakHours.map((p) => p.toMap()).toList(),
      };

  factory StationReport.fromMap(Map<String, dynamic> m) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) fromMap) =>
        (m[key] as List<dynamic>? ?? const [])
            .map((e) => fromMap(e as Map<String, dynamic>))
            .toList();

    return StationReport(
      period: ReportPeriod.fromId(m['period'] as String?),
      totalSales: (m['totalSales'] as num?)?.toDouble() ?? 0,
      salesChangePct: (m['salesChangePct'] as num?)?.toDouble() ?? 0,
      orderCount: (m['orderCount'] as num?)?.toInt() ?? 0,
      orderChangePct: (m['orderChangePct'] as num?)?.toDouble() ?? 0,
      avgOrder: (m['avgOrder'] as num?)?.toDouble() ?? 0,
      avgOrderChangePct: (m['avgOrderChangePct'] as num?)?.toDouble() ?? 0,
      rating: (m['rating'] as num?)?.toDouble() ?? 0,
      visits: (m['visits'] as num?)?.toInt(),
      conversionRate: (m['conversionRate'] as num?)?.toDouble(),
      salesTrend: list('salesTrend', SalesPoint.fromMap),
      status: StatusBreakdown.fromMap(
          m['status'] as Map<String, dynamic>? ?? const {}),
      topProducts: list('topProducts', LabeledValue.fromMap),
      peakHours: list('peakHours', LabeledValue.fromMap),
    );
  }
}
