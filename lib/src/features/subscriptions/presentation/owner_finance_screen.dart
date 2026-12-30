import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../application/owner_finance_providers.dart';

const _ruleLabels = {
  'monthly': 'تسوية شهرية — نهاية كل شهر',
  'cycle10': 'دورة كل 10 أيام',
  'byVolume': 'حسب حجم المبيعات',
  'custom': 'عند تجاوز حد مالي مخصّص',
};

/// شاشة العمولات والمستحقات لصاحب المحطة — تعكس ما يحصّله المشرف.
class OwnerFinanceScreen extends ConsumerWidget {
  const OwnerFinanceScreen({super.key});

  String _m(double v) =>
      '${v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1)} د.أ';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fin = ref.watch(ownerFinanceProvider);
    final settlements = ref.watch(mySettlementsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('العمولات والمستحقات'), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!fin.complete)
            Container(
              key: const ValueKey('finance-incomplete'),
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warningSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'تعذّر تحميل كل الطلبات أو التسويات من الخادم الآن، فالأرقام '
                'أدناه قد تكون ناقصة. تحقق من الاتصال ثم افتح الصفحة مجدداً.',
                style: TextStyle(fontSize: 12.5, height: 1.5),
              ),
            ),
          // بطاقة المديونية الرئيسية
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: fin.debt > 0
                    ? [AppColors.danger, AppColors.dangerInk]
                    : [AppColors.success, AppColors.successInk],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(fin.debt > 0 ? 'المستحق عليك للمنصّة' : 'لا مديونية حالياً',
                    style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 6),
                Text(_m(fin.debt),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.info_outline,
                        color: Colors.white70, size: 16),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        fin.debt > 0
                            ? 'تُحصَّل عمولة المنصّة وفق: ${_ruleLabels[fin.rule] ?? ''}'
                            : 'كل مستحقاتك محصّلة. شكراً!',
                        style: const TextStyle(
                            color: Colors.white, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _stat('حجم مبيعاتك', _m(fin.sales), Icons.trending_up),
              const SizedBox(width: 12),
              _stat('عمولة المنصّة (${(fin.rate * 100).round()}%)',
                  _m(fin.commission), Icons.percent),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _stat('محصّلة', _m(fin.collected), Icons.check_circle,
                  color: AppColors.successInk),
              const SizedBox(width: 12),
              _stat('متبقّية', _m(fin.debt), Icons.schedule,
                  color: fin.debt > 0 ? AppColors.danger : AppColors.textSecondary),
            ],
          ),
          const SizedBox(height: 24),
          const Text('سجل التحصيلات',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 10),
          settlements.when(
            loading: () =>
                const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text('$e'),
            data: (list) => list.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(
                      child: Text('لا توجد تحصيلات بعد',
                          style: TextStyle(color: AppColors.textSecondary)),
                    ),
                  )
                : Column(
                    children: [
                      for (final s in list)
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.receipt_long,
                                  color: AppColors.primary),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(s.note,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700)),
                                    if (s.collectedAt != null)
                                      Text(
                                        '${s.collectedAt!.year}/${s.collectedAt!.month}/${s.collectedAt!.day}',
                                        style: const TextStyle(
                                            color: AppColors.textSecondary,
                                            fontSize: 12),
                                      ),
                                  ],
                                ),
                              ),
                              Text('- ${_m(s.amount)}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.successInk)),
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

  Widget _stat(String label, String value, IconData icon, {Color? color}) =>
      Expanded(
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color ?? AppColors.primary, size: 20),
              const SizedBox(height: 8),
              Text(value,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700)),
              Text(label,
                  style: const TextStyle(
                      color: AppColors.textSecondary, fontSize: 12)),
            ],
          ),
        ),
      );
}
