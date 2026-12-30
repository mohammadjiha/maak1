import 'package:flutter/foundation.dart';

/// الفترة الزمنية المختارة للتقرير.
///
/// الفترات متحركة تنتهي الآن (لا أسبوع ولا شهر تقويمي)، والعناوين تقول ذلك.
enum ReportPeriod {
  day('اليوم', 'اليوم منذ منتصف الليل'),
  week('٧ أيام', 'آخر ٧ أيام مع اليوم'),
  month('٣٠ يوماً', 'آخر ٣٠ يوماً مع اليوم'),
  year('١٢ شهراً', 'آخر ١٢ شهراً مع الشهر الحالي');

  const ReportPeriod(this.label, this.description);

  /// عنوان قصير لأزرار الفترة.
  final String label;

  /// تعريف الفترة كاملاً (بتوقيت عمّان).
  final String description;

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
    this.rejected = 0,
  });

  final int completed;
  final int inProgress;

  /// أُلغي (من العميل أو الإدارة أو تلقائياً، أو من المحطة بعد قبوله).
  final int cancelled;

  /// رفضته المحطة قبل قبوله.
  final int rejected;

  int get total => completed + inProgress + cancelled + rejected;

  double _pct(int v) => total == 0 ? 0 : v / total;
  double get completedPct => _pct(completed);
  double get inProgressPct => _pct(inProgress);
  double get cancelledPct => _pct(cancelled);
  double get rejectedPct => _pct(rejected);

  Map<String, dynamic> toMap() => {
    'completed': completed,
    'inProgress': inProgress,
    'cancelled': cancelled,
    'rejected': rejected,
  };

  factory StatusBreakdown.fromMap(Map<String, dynamic> m) => StatusBreakdown(
    completed: (m['completed'] as num?)?.toInt() ?? 0,
    inProgress: (m['inProgress'] as num?)?.toInt() ?? 0,
    cancelled: (m['cancelled'] as num?)?.toInt() ?? 0,
    rejected: (m['rejected'] as num?)?.toInt() ?? 0,
  );
}

/// تقرير محطة كامل لفترة محدّدة — يُحسب من الطلبات ويُخزَّن على الجهاز كاش.
@immutable
class StationReport {
  const StationReport({
    required this.period,
    required this.totalSales,
    this.productSales = 0,
    this.deliveryFees = 0,
    this.discounts = 0,
    required this.salesChangePct,
    required this.orderCount,
    required this.orderChangePct,
    required this.avgOrder,
    required this.avgOrderChangePct,
    required this.rating,
    this.ratingCount = 0,
    this.visits,
    this.conversionRate,
    this.salesTrend = const [],
    this.status = const StatusBreakdown(),
    this.topProducts = const [],
    this.peakHours = const [],
  });

  final ReportPeriod period;

  /// قيمة الطلبات المُسلَّمة (إجمالي الفاتورة: منتجات + توصيل + طابق − خصم).
  /// ليست مبلغاً محصّلاً مؤكداً ولا صافي إيراد المحطة بعد العمولة.
  final double totalSales;

  /// منها: قيمة المنتجات، ورسوم التوصيل والطابق، والخصومات.
  final double productSales;
  final double deliveryFees;
  final double discounts;

  /// نسبة تغيّر المبيعات عن الفترة السابقة المماثلة (٪). null إذا لم يكن في
  /// الفترة السابقة ما يُقاس عليه.
  final double? salesChangePct;
  final int orderCount;
  final double? orderChangePct;
  final double avgOrder;
  final double? avgOrderChangePct;

  /// متوسط تقييم المحطة (من ٥) وعدد التقييمات التي بُني عليها.
  final double rating;
  final int ratingCount;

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
    salesChangePct: null,
    orderCount: 0,
    orderChangePct: null,
    avgOrder: 0,
    avgOrderChangePct: null,
    rating: 0,
  );

  Map<String, dynamic> toMap() => {
    'period': period.name,
    'totalSales': totalSales,
    'productSales': productSales,
    'deliveryFees': deliveryFees,
    'discounts': discounts,
    'salesChangePct': salesChangePct,
    'orderCount': orderCount,
    'orderChangePct': orderChangePct,
    'avgOrder': avgOrder,
    'avgOrderChangePct': avgOrderChangePct,
    'rating': rating,
    'ratingCount': ratingCount,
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
      productSales: (m['productSales'] as num?)?.toDouble() ?? 0,
      deliveryFees: (m['deliveryFees'] as num?)?.toDouble() ?? 0,
      discounts: (m['discounts'] as num?)?.toDouble() ?? 0,
      salesChangePct: (m['salesChangePct'] as num?)?.toDouble(),
      orderCount: (m['orderCount'] as num?)?.toInt() ?? 0,
      orderChangePct: (m['orderChangePct'] as num?)?.toDouble(),
      avgOrder: (m['avgOrder'] as num?)?.toDouble() ?? 0,
      avgOrderChangePct: (m['avgOrderChangePct'] as num?)?.toDouble(),
      rating: (m['rating'] as num?)?.toDouble() ?? 0,
      ratingCount: (m['ratingCount'] as num?)?.toInt() ?? 0,
      visits: (m['visits'] as num?)?.toInt(),
      conversionRate: (m['conversionRate'] as num?)?.toDouble(),
      salesTrend: list('salesTrend', SalesPoint.fromMap),
      status: StatusBreakdown.fromMap(
        m['status'] as Map<String, dynamic>? ?? const {},
      ),
      topProducts: list('topProducts', LabeledValue.fromMap),
      peakHours: list('peakHours', LabeledValue.fromMap),
    );
  }
}
