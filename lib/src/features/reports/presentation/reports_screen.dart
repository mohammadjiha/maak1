import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../../alerts/presentation/alerts_bell_button.dart';
import '../application/reports_providers.dart';
import '../domain/station_report.dart';

const _currency = 'د.أ';
const _green = Color(0xFF1FA971);
const _red = Color(0xFFE5484D);

String _money(double v) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  return '${neg ? '-' : ''}${_group(parts[0])}.${parts[1]}';
}

String _intFmt(num v) => _group(v.round().toString());

String _group(String digits) {
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

String _pct(double v) => '${v >= 0 ? '+' : ''}${v.toStringAsFixed(1)}%';

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reportAsync = ref.watch(stationReportProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('التقارير والتحليلات',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
        actions: const [
          AlertsBellButton(),
        ],
      ),
      body: reportAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _ErrorView(
            onRetry: () => ref.invalidate(stationOrdersProvider)),
        data: (report) => _ReportBody(report: report),
      ),
    );
  }
}

void _comingSoon(BuildContext context) {
  showAppSnack(context, 'ستتوفر هذه الخدمة قريباً');
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.cloud_off, size: 56, color: Colors.grey),
          const SizedBox(height: 12),
          const Text('تعذّر تحميل التقارير',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          ElevatedButton(onPressed: onRetry, child: const Text('إعادة المحاولة')),
        ],
      ),
    );
  }
}

class _ReportBody extends ConsumerWidget {
  const _ReportBody({required this.report});
  final StationReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(selectedPeriodProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PeriodSelector(
            selected: period,
            onSelect: (p) =>
                ref.read(selectedPeriodProvider.notifier).select(p),
          ),
          const SizedBox(height: 16),
          _SalesCard(report: report),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _KpiCard(
                  title: 'عدد الطلبات',
                  value: _intFmt(report.orderCount),
                  changePct: report.orderChangePct,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _KpiCard(
                  title: 'متوسط الطلب',
                  value: '${_money(report.avgOrder)} $_currency',
                  changePct: report.avgOrderChangePct,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _KpiCard(
                  title: 'زيارات المتجر',
                  value: report.visits == null
                      ? '—'
                      : _intFmt(report.visits!),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _KpiCard(
                  title: 'معدل التحويل',
                  value: report.conversionRate == null
                      ? '—'
                      : '${(report.conversionRate! * 100).toStringAsFixed(1)}%',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _RatingCard(rating: report.rating),
          const SizedBox(height: 16),
          _SalesTrendCard(points: report.salesTrend),
          const SizedBox(height: 16),
          _StatusCard(status: report.status),
          const SizedBox(height: 16),
          _TopProductsCard(products: report.topProducts),
          const SizedBox(height: 16),
          _PeakHoursCard(bars: report.peakHours),
          const SizedBox(height: 20),
          SizedBox(
            height: 50,
            child: ElevatedButton.icon(
              onPressed: () => _comingSoon(context),
              icon: const Icon(Icons.file_download_outlined,
                  color: Colors.white),
              label: const Text('تصدير التقرير كامل',
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryDark,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

// ــــــــــــــــ منتقي الفترة ــــــــــــــــ

class _PeriodSelector extends StatelessWidget {
  const _PeriodSelector({required this.selected, required this.onSelect});
  final ReportPeriod selected;
  final ValueChanged<ReportPeriod> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          for (final p in ReportPeriod.values)
            Expanded(
              child: GestureDetector(
                onTap: () => onSelect(p),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: p == selected
                        ? AppColors.primary
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    p.label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: p == selected ? Colors.white : Colors.grey,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ــــــــــــــــ بطاقات المؤشرات ــــــــــــــــ

BoxDecoration _cardDecoration() => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.grey.shade200),
    );

class _ChangeBadge extends StatelessWidget {
  const _ChangeBadge({required this.pct});
  final double pct;

  @override
  Widget build(BuildContext context) {
    final up = pct >= 0;
    final color = up ? _green : _red;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(up ? Icons.arrow_upward : Icons.arrow_downward,
              color: color, size: 12),
          const SizedBox(width: 2),
          Text(_pct(pct),
              style: TextStyle(
                  color: color, fontSize: 11, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

class _SalesCard extends StatelessWidget {
  const _SalesCard({required this.report});
  final StationReport report;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _ChangeBadge(pct: report.salesChangePct),
              const Text('إجمالي المبيعات',
                  style: TextStyle(color: Colors.grey, fontSize: 13)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: _MiniBars(
                    values: [for (final p in report.salesTrend) p.value],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(_money(report.totalSales),
                      style: const TextStyle(
                          color: AppColors.navy,
                          fontSize: 24,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(width: 4),
                  const Text(_currency,
                      style: TextStyle(color: Colors.grey, fontSize: 12)),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.title, required this.value, this.changePct});
  final String title;
  final String value;
  final double? changePct;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(title,
              style: const TextStyle(color: Colors.grey, fontSize: 12)),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(value,
                style: const TextStyle(
                    color: AppColors.navy,
                    fontSize: 20,
                    fontWeight: FontWeight.bold)),
          ),
          if (changePct != null) ...[
            const SizedBox(height: 8),
            _ChangeBadge(pct: changePct!),
          ],
        ],
      ),
    );
  }
}

class _RatingCard extends StatelessWidget {
  const _RatingCard({required this.rating});
  final double rating;

  @override
  Widget build(BuildContext context) {
    final full = rating.floor();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: _cardDecoration(),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              for (var i = 0; i < 5; i++)
                Icon(
                  i < full ? Icons.star : Icons.star_border,
                  color: Colors.amber,
                  size: 20,
                ),
            ],
          ),
          Row(
            children: [
              const Text('متوسط التقييم',
                  style: TextStyle(color: Colors.grey, fontSize: 12)),
              const SizedBox(width: 10),
              Text('${rating.toStringAsFixed(1)} / 5.0',
                  style: const TextStyle(
                      color: AppColors.navy,
                      fontSize: 16,
                      fontWeight: FontWeight.bold)),
            ],
          ),
        ],
      ),
    );
  }
}

// ــــــــــــــــ نمو المبيعات ــــــــــــــــ

class _SalesTrendCard extends StatelessWidget {
  const _SalesTrendCard({required this.points});
  final List<SalesPoint> points;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              GestureDetector(
                onTap: () =>
                    showAppSnack(context, 'التقارير التفصيلية قريباً'),
                child: const Text('عرض التفاصيل',
                    style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold)),
              ),
              const Text('نمو المبيعات',
                  style: TextStyle(
                      color: AppColors.navy,
                      fontSize: 14,
                      fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 140,
            child: CustomPaint(
              painter: _AreaLinePainter(
                values: [for (final p in points) p.value],
                color: AppColors.primary,
              ),
              child: const SizedBox.expand(),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final p in points)
                Expanded(
                  child: Text(p.label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: Colors.grey, fontSize: 9)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ــــــــــــــــ حالات الطلبات ــــــــــــــــ

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.status});
  final StatusBreakdown status;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Align(
            alignment: Alignment.centerRight,
            child: Text('حالات الطلبات',
                style: TextStyle(
                    color: AppColors.navy,
                    fontSize: 14,
                    fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _LegendRow(
                        color: _green,
                        label: 'مكتملة',
                        pct: status.completedPct),
                    const SizedBox(height: 12),
                    _LegendRow(
                        color: AppColors.primary,
                        label: 'قيد التنفيذ',
                        pct: status.inProgressPct),
                    const SizedBox(height: 12),
                    _LegendRow(
                        color: _red,
                        label: 'ملغاة',
                        pct: status.cancelledPct),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              SizedBox(
                width: 110,
                height: 110,
                child: CustomPaint(
                  painter: _DonutPainter(
                    completed: status.completedPct,
                    inProgress: status.inProgressPct,
                    cancelled: status.cancelledPct,
                    completedColor: _green,
                    inProgressColor: AppColors.primary,
                    cancelledColor: _red,
                  ),
                  child: Center(
                    child: Text('${status.total}',
                        style: const TextStyle(
                            color: AppColors.navy,
                            fontSize: 22,
                            fontWeight: FontWeight.bold)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow(
      {required this.color, required this.label, required this.pct});
  final Color color;
  final String label;
  final double pct;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text('${(pct * 100).round()}%',
            style: const TextStyle(
                color: AppColors.navy,
                fontSize: 12,
                fontWeight: FontWeight.bold)),
        const SizedBox(width: 8),
        Text(label,
            style: const TextStyle(color: Colors.grey, fontSize: 12)),
        const SizedBox(width: 8),
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
      ],
    );
  }
}

// ــــــــــــــــ الأكثر مبيعاً ــــــــــــــــ

class _TopProductsCard extends StatelessWidget {
  const _TopProductsCard({required this.products});
  final List<LabeledValue> products;

  @override
  Widget build(BuildContext context) {
    final maxValue = products.isEmpty
        ? 1.0
        : products.map((p) => p.value).reduce(math.max);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Align(
            alignment: Alignment.centerRight,
            child: Text('الأكثر مبيعاً',
                style: TextStyle(
                    color: AppColors.navy,
                    fontSize: 14,
                    fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 16),
          if (products.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('لا توجد مبيعات بعد',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey, fontSize: 12)),
            )
          else
            for (final p in products) ...[
              _ProductBar(
                  name: p.label,
                  value: p.value,
                  fraction: maxValue == 0 ? 0 : p.value / maxValue),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}

class _ProductBar extends StatelessWidget {
  const _ProductBar(
      {required this.name, required this.value, required this.fraction});
  final String name;
  final double value;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('${_intFmt(value)} وحدة مباعة',
                style: const TextStyle(color: Colors.grey, fontSize: 11)),
            Text(name,
                style: const TextStyle(
                    color: AppColors.navy,
                    fontSize: 12,
                    fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: fraction.clamp(0, 1),
            backgroundColor: AppColors.background,
            valueColor:
                const AlwaysStoppedAnimation<Color>(AppColors.primary),
            minHeight: 8,
          ),
        ),
      ],
    );
  }
}

// ــــــــــــــــ أوقات الذروة ــــــــــــــــ

class _PeakHoursCard extends StatelessWidget {
  const _PeakHoursCard({required this.bars});
  final List<LabeledValue> bars;

  @override
  Widget build(BuildContext context) {
    final maxValue =
        bars.isEmpty ? 1.0 : bars.map((b) => b.value).reduce(math.max);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Align(
            alignment: Alignment.centerRight,
            child: Text('أوقات الذروة',
                style: TextStyle(
                    color: AppColors.navy,
                    fontSize: 14,
                    fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 120,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final b in bars)
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(_intFmt(b.value),
                            style: const TextStyle(
                                color: Colors.grey, fontSize: 9)),
                        const SizedBox(height: 4),
                        Container(
                          margin:
                              const EdgeInsets.symmetric(horizontal: 4),
                          height: 80.0 *
                              (maxValue == 0
                                      ? 0.0
                                      : (b.value / maxValue))
                                  .clamp(0.05, 1.0),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(b.label,
                            style: const TextStyle(
                                color: Colors.grey, fontSize: 9)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ــــــــــــــــ الرسوم المصغّرة ــــــــــــــــ

/// أعمدة صغيرة (سبارك لاين) في بطاقة المبيعات.
class _MiniBars extends StatelessWidget {
  const _MiniBars({required this.values});
  final List<double> values;

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) return const SizedBox.shrink();
    final maxValue = values.reduce(math.max);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final v in values)
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              height: 44.0 *
                  (maxValue == 0 ? 0.0 : (v / maxValue)).clamp(0.08, 1.0),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
      ],
    );
  }
}

/// منحنى مساحي لنمو المبيعات.
class _AreaLinePainter extends CustomPainter {
  _AreaLinePainter({required this.values, required this.color});
  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final maxValue = values.reduce(math.max);
    final minValue = values.reduce(math.min);
    final range = (maxValue - minValue).abs() < 1e-9 ? 1.0 : maxValue - minValue;

    // ملاحظة: في RTL يظل المحور السيني من اليسار لليمين زمنياً.
    final dx = size.width / (values.length - 1);
    Offset pointAt(int i) {
      final x = dx * i;
      final norm = (values[i] - minValue) / range;
      final y = size.height - norm * (size.height - 8) - 4;
      return Offset(x, y);
    }

    final path = Path()..moveTo(pointAt(0).dx, pointAt(0).dy);
    for (var i = 1; i < values.length; i++) {
      final prev = pointAt(i - 1);
      final curr = pointAt(i);
      final midX = (prev.dx + curr.dx) / 2;
      path.cubicTo(midX, prev.dy, midX, curr.dy, curr.dx, curr.dy);
    }

    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.25), color.withValues(alpha: 0.0)],
        ).createShader(Offset.zero & size),
    );

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _AreaLinePainter old) =>
      old.values != values || old.color != color;
}

/// دائرة مجوّفة لتوزيع حالات الطلبات.
class _DonutPainter extends CustomPainter {
  _DonutPainter({
    required this.completed,
    required this.inProgress,
    required this.cancelled,
    required this.completedColor,
    required this.inProgressColor,
    required this.cancelledColor,
  });

  final double completed;
  final double inProgress;
  final double cancelled;
  final Color completedColor;
  final Color inProgressColor;
  final Color cancelledColor;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 14.0;
    final rect = Offset.zero & size;
    final center = rect.center;
    final radius = (math.min(size.width, size.height) - stroke) / 2;
    final arcRect = Rect.fromCircle(center: center, radius: radius);

    final track = Paint()
      ..color = AppColors.background
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawCircle(center, radius, track);

    var start = -math.pi / 2;
    const gap = 0.05;

    void arc(double fraction, Color color) {
      if (fraction <= 0) return;
      final sweep = fraction * 2 * math.pi - gap;
      if (sweep <= 0) return;
      canvas.drawArc(
        arcRect,
        start + gap / 2,
        sweep,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
      start += fraction * 2 * math.pi;
    }

    arc(completed, completedColor);
    arc(inProgress, inProgressColor);
    arc(cancelled, cancelledColor);
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.completed != completed ||
      old.inProgress != inProgress ||
      old.cancelled != cancelled;
}
