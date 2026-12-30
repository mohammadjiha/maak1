import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_errors.dart';
import '../../../core/ui/ds.dart';
import '../../../core/ui/skeletons.dart';
import '../../alerts/presentation/alerts_bell_button.dart';
import '../application/reports_providers.dart';
import '../domain/station_report.dart';

const _currency = 'د.أ';
const _green = AppColors.success;
const _red = AppColors.danger;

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

String _pct(double v) {
  final text = v.abs().toStringAsFixed(1);
  if (text == '0.0') return '0%';
  return '${v > 0 ? '+' : '-'}$text%';
}

/// «الرئيسية» لصاحب المحطة: ملخّص المبيعات والطلبات للفترة المختارة.
class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reportAsync = ref.watch(stationReportProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('لوحة المحطة'),
        actions: const [AlertsBellButton(), SizedBox(width: 8)],
      ),
      body: reportAsync.when(
        loading: () => const SkeletonList(count: 4),
        error: (e, _) => AppErrorView(
          error: e,
          title: 'تعذّر تحميل التقارير',
          onRetry: () => ref.invalidate(stationOrdersProvider),
        ),
        data: (view) => _ReportBody(view: view),
      ),
    );
  }
}

class _ReportBody extends ConsumerWidget {
  const _ReportBody({required this.view});
  final ReportView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = view.report;
    final period = ref.watch(selectedPeriodProvider);
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(stationOrdersProvider),
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 4, 16, listBottomPadding(context, 28)),
        children: [
          SegmentedTabs(
            labels: [for (final p in ReportPeriod.values) p.label],
            index: ReportPeriod.values.indexOf(period),
            onChanged: (i) => ref
                .read(selectedPeriodProvider.notifier)
                .select(ReportPeriod.values[i]),
          ),
          const SizedBox(height: 6),
          Text(
            '${period.description} · بتوقيت عمّان · المبيعات بوقت التسليم، والطلبات بوقت الإنشاء',
            key: const ValueKey('report-period-definition'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.textSecondary,
            ),
          ),
          if (view.isStale) ...[
            const SizedBox(height: 8),
            _StaleNotice(
              cachedAt: view.cachedAt!,
              failed: view.error != null,
              onRetry: () => ref.invalidate(stationOrdersProvider),
            ),
          ],
          const SizedBox(height: 10),
          _SalesCard(report: report),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _KpiCard(
                  icon: Icons.receipt_long_rounded,
                  title: 'الطلبات (عدا الملغاة)',
                  value: _intFmt(report.orderCount),
                  changePct: report.orderChangePct,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _KpiCard(
                  icon: Icons.shopping_basket_outlined,
                  title: 'متوسط الطلب المُسلَّم',
                  value: '${_money(report.avgOrder)} $_currency',
                  changePct: report.avgOrderChangePct,
                ),
              ),
            ],
          ),
          // الزيارات ومعدل التحويل يحتاجان مصدر أحداث لا يُسجَّل بعد في
          // Firebase، فنخفي بطاقتيهما بدل عرض "—" دائماً.
          if (report.visits != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _KpiCard(
                    icon: Icons.visibility_outlined,
                    title: 'زيارات المتجر',
                    value: _intFmt(report.visits!),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _KpiCard(
                    icon: Icons.trending_up_rounded,
                    title: 'معدل التحويل',
                    value: report.conversionRate == null
                        ? '—'
                        : '${(report.conversionRate! * 100).toStringAsFixed(1)}%',
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          _RatingCard(rating: report.rating, count: report.ratingCount),
          const SectionHeader(title: 'قيمة المُسلَّم عبر الفترة'),
          _SalesTrendCard(points: report.salesTrend),
          const SectionHeader(title: 'حالات طلبات الفترة'),
          _StatusCard(status: report.status),
          const SectionHeader(title: 'الأكثر مبيعاً (طلبات مُسلَّمة)'),
          _TopProductsCard(products: report.topProducts),
          const SectionHeader(title: 'أوقات ذروة الطلبات'),
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'متى أنشأ العملاء طلباتهم غير الملغاة (بتوقيت عمّان).',
              style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
            ),
          ),
          _PeakHoursCard(bars: report.peakHours),
        ],
      ),
    );
  }
}

/// الأرقام المعروضة محفوظة على الجهاز، لا من الخادم الآن.
class _StaleNotice extends StatelessWidget {
  const _StaleNotice({
    required this.cachedAt,
    required this.failed,
    required this.onRetry,
  });

  final DateTime cachedAt;
  final bool failed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = cachedAt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    final when = '${t.day}/${t.month} ${two(t.hour)}:${two(t.minute)}';
    return Container(
      key: const ValueKey('report-stale-notice'),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: failed ? AppColors.dangerSoft : AppColors.warningSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            failed ? Icons.cloud_off_rounded : Icons.history_rounded,
            size: 18,
            color: failed ? AppColors.danger : AppColors.warningInk,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              failed
                  ? 'تعذّر التحديث من الخادم. هذه آخر أرقام محفوظة ($when) '
                        'وقد لا تكون حالية.'
                  : 'جارٍ التحديث… تعرض آخر أرقام محفوظة ($when).',
              style: const TextStyle(fontSize: 12, height: 1.4),
            ),
          ),
          if (failed)
            TextButton(onPressed: onRetry, child: const Text('إعادة')),
        ],
      ),
    );
  }
}

// ــــــــــــــــ بطاقات المؤشرات ــــــــــــــــ

class _ChangeBadge extends StatelessWidget {
  const _ChangeBadge({required this.pct, this.onDark = false});
  final double pct;

  /// على الخلفية الكحلية نستخدم شارة بيضاء شفافة.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final flat = _pct(pct) == '0%';
    final up = pct > 0;
    final fg = onDark
        ? Colors.white
        : flat
        ? AppColors.textSecondary
        : (up ? AppColors.successInk : AppColors.dangerInk);
    final bg = onDark
        ? Colors.white.withValues(alpha: 0.16)
        : flat
        ? AppColors.water50
        : (up ? AppColors.successSoft : AppColors.dangerSoft);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            flat
                ? Icons.remove_rounded
                : (up
                      ? Icons.arrow_upward_rounded
                      : Icons.arrow_downward_rounded),
            color: fg,
            size: 13,
          ),
          const SizedBox(width: 2),
          Text(
            _pct(pct),
            textDirection: TextDirection.ltr,
            style: TextStyle(
              color: fg,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// بطاقة المبيعات الرئيسية: كحلية بتدرّج مائي، الرقم الكبير والتغيّر والأعمدة.
class _SalesCard extends StatelessWidget {
  const _SalesCard({required this.report});
  final StationReport report;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: AppRadius.card,
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.navy, AppColors.primaryDark],
        ),
        boxShadow: AppShadows.primaryGlow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.payments_outlined,
                color: Colors.white70,
                size: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'قيمة الطلبات المُسلَّمة · ${report.period.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ),
              if (report.salesChangePct != null) ...[
                const SizedBox(width: 8),
                _ChangeBadge(pct: report.salesChangePct!, onDark: true),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // المبالغ الكبيرة تُصغَّر بدل أن تتجاوز عرض البطاقة.
              Flexible(
                flex: 3,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        _money(report.totalSales),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 30,
                          height: 1.1,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        _currency,
                        style: TextStyle(color: Colors.white70, fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 44,
                  child: _MiniBars(
                    values: [for (final p in report.salesTrend) p.value],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'منتجات ${_money(report.productSales)} · توصيل وطابق '
            '${_money(report.deliveryFees)}'
            '${report.discounts > 0 ? ' · خصم ${_money(report.discounts)}' : ''} '
            '$_currency',
            key: const ValueKey('sales-breakdown'),
            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
          ),
          const SizedBox(height: 2),
          const Text(
            'قيمة الفواتير، لا مبلغاً محصّلاً مؤكداً ولا صافياً بعد العمولة.',
            style: TextStyle(color: Colors.white54, fontSize: 10.5),
          ),
        ],
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.icon,
    required this.title,
    required this.value,
    this.changePct,
  });
  final IconData icon;
  final String title;
  final String value;
  final double? changePct;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.water50,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: AppColors.primary),
              ),
              const Spacer(),
              if (changePct != null)
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: _ChangeBadge(pct: changePct!),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              style: const TextStyle(
                color: AppColors.navy,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _RatingCard extends StatelessWidget {
  const _RatingCard({required this.rating, required this.count});
  final double rating;
  final int count;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.warningSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.star_rounded,
              size: 19,
              color: AppColors.star,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'التقييم العام · كل الفترات',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            flex: 2,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (count == 0)
                    const Text(
                      'لا توجد تقييمات بعد',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    )
                  else ...[
                    for (var i = 1; i <= 5; i++)
                      Icon(
                        rating >= i
                            ? Icons.star_rounded
                            : (rating >= i - 0.5
                                  ? Icons.star_half_rounded
                                  : Icons.star_outline_rounded),
                        color: AppColors.star,
                        size: 18,
                      ),
                    const SizedBox(width: 8),
                    Text(
                      rating.toStringAsFixed(1),
                      style: const TextStyle(
                        color: AppColors.navy,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '($count)',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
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
    final hasSales = points.any((p) => p.value > 0);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 140,
            child: hasSales
                ? CustomPaint(
                    painter: _AreaLinePainter(
                      values: [for (final p in points) p.value],
                      color: AppColors.primary,
                    ),
                    child: const SizedBox.expand(),
                  )
                : const Center(
                    child: Text(
                      'لا توجد مبيعات في هذه الفترة بعد',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 8),
          // المحور الزمني يُقرأ من اليسار لليمين مثل المنحنى.
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              children: [
                for (final p in points)
                  Expanded(
                    child: Text(
                      p.label,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.visible,
                      softWrap: false,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 10,
                      ),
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

// ــــــــــــــــ حالات الطلبات ــــــــــــــــ

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.status});
  final StatusBreakdown status;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          SizedBox(
            width: 112,
            height: 112,
            child: CustomPaint(
              painter: _DonutPainter(
                completed: status.completedPct,
                inProgress: status.inProgressPct,
                // الأحمر = كل ما لم يكتمل بإلغاء أو رفض (تفصيله في القائمة).
                cancelled: status.cancelledPct + status.rejectedPct,
                completedColor: _green,
                inProgressColor: AppColors.primary,
                cancelledColor: _red,
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${status.total}',
                      style: const TextStyle(
                        color: AppColors.navy,
                        fontSize: 22,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Text(
                      'طلب',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              children: [
                _LegendRow(
                  color: _green,
                  label: 'مكتملة',
                  pct: status.completedPct,
                ),
                const SizedBox(height: 12),
                _LegendRow(
                  color: AppColors.primary,
                  label: 'قيد التنفيذ',
                  pct: status.inProgressPct,
                ),
                const SizedBox(height: 12),
                _LegendRow(
                  color: _red,
                  label: 'ملغاة',
                  pct: status.cancelledPct,
                ),
                const SizedBox(height: 12),
                _LegendRow(
                  color: _red,
                  label: 'رفضتها المحطة',
                  pct: status.rejectedPct,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.color,
    required this.label,
    required this.pct,
  });
  final Color color;
  final String label;
  final double pct;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
        ),
        Text(
          '${(pct * 100).round()}%',
          style: const TextStyle(
            color: AppColors.navy,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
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
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (products.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'لا توجد مبيعات في هذه الفترة بعد',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
              ),
            )
          else
            for (var i = 0; i < products.length; i++) ...[
              _ProductBar(
                rank: i + 1,
                name: products[i].label,
                value: products[i].value,
                fraction: maxValue == 0 ? 0 : products[i].value / maxValue,
              ),
              const SizedBox(height: 14),
            ],
        ],
      ),
    );
  }
}

class _ProductBar extends StatelessWidget {
  const _ProductBar({
    required this.rank,
    required this.name,
    required this.value,
    required this.fraction,
  });
  final int rank;
  final String name;
  final double value;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: rank == 1 ? AppColors.primary : AppColors.water50,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                '$rank',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: rank == 1 ? Colors.white : AppColors.primaryDark,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '${_intFmt(value)} وحدة',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: fraction.clamp(0, 1),
            backgroundColor: AppColors.water50,
            valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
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
    final maxValue = bars.isEmpty
        ? 1.0
        : bars.map((b) => b.value).reduce(math.max);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
      child: SizedBox(
        height: 130,
        // الساعات تُقرأ من اليسار لليمين.
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final b in bars)
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        _intFmt(b.value),
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 10,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        height:
                            80.0 *
                            (maxValue == 0 ? 0.0 : (b.value / maxValue)).clamp(
                              0.05,
                              1.0,
                            ),
                        decoration: BoxDecoration(
                          gradient: b.value == maxValue && maxValue > 0
                              ? const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [AppColors.primary, AppColors.navy],
                                )
                              : null,
                          color: b.value == maxValue && maxValue > 0
                              ? null
                              : AppColors.water200,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        b.label,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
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
      // الزمن من اليسار لليمين كما في منحنى النمو.
      textDirection: TextDirection.ltr,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final v in values)
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              height:
                  44.0 *
                  (maxValue == 0 ? 0.0 : (v / maxValue)).clamp(0.08, 1.0),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.55),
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
    // المحور الصادي يبدأ من الصفر كي لا يُضخَّم فرق بسيط بين الشرائح.
    final maxValue = values.reduce(math.max);
    final range = maxValue <= 0 ? 1.0 : maxValue;

    // ملاحظة: في RTL يظل المحور السيني من اليسار لليمين زمنياً.
    // كل نقطة في منتصف خانتها كي تقع فوق عنوانها في المحور تماماً.
    final dx = size.width / values.length;
    Offset pointAt(int i) {
      final x = dx * (i + 0.5);
      final norm = values[i].clamp(0, range) / range;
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
      ..lineTo(pointAt(values.length - 1).dx, size.height)
      ..lineTo(pointAt(0).dx, size.height)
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
      ..color = AppColors.water50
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
