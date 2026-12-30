import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/ui/ds.dart';
import '../../../../core/ui/paged_list.dart';
import '../../../subscriptions/domain/commission.dart';
import '../../../stations/domain/station.dart';
import '../../application/admin_providers.dart';
import '../../data/admin_repository.dart';
import '../admin_nav.dart';
import '../widgets/admin_ui.dart';
import 'admin_stations_screen.dart';

const _rules = [
  ('monthly', 'تسوية شهرية', 'نهاية كل شهر لكافة المبيعات'),
  ('cycle10', 'دورة 10 أيام', 'طلب التحصيل كل 10 أيام'),
  ('byVolume', 'حسب حجم المبيعات', 'التحصيل كل عدد معيّن من القوارير'),
  ('custom', 'حد مالي مخصّص', 'التحصيل عند تجاوز مبلغ معيّن'),
];

enum _FinStatus { all, overdue, active, collected }

class _StationFin {
  _StationFin(this.station, this.sales, this.rate, this.commission,
      this.collected, this.limit);
  final Station station;
  final double sales;

  /// النسبة الحالية (للعرض). العمولة نفسها مجموع لقطات الطلبات وقت تسليمها.
  final double rate;
  final double commission;
  final double collected;
  final double limit;
  double get debt => commissionDebt(commission, collected);
  _FinStatus get status => debt <= 0.01 && commission > 0
      ? _FinStatus.collected
      : debt >= limit
          ? _FinStatus.overdue
          : _FinStatus.active;
}

/// العمولات والمديونيات: حساب كل محطة، قاعدة التسوية، وتسجيل التحصيل.
class AdminFinanceScreen extends ConsumerStatefulWidget {
  const AdminFinanceScreen({super.key});

  @override
  ConsumerState<AdminFinanceScreen> createState() => _AdminFinanceScreenState();
}

class _AdminFinanceScreenState extends ConsumerState<AdminFinanceScreen> {
  String _q = '';
  _FinStatus _filter = _FinStatus.all;
  String? _rule;
  final _threshold = TextEditingController();
  bool _thresholdLoaded = false;

  @override
  void dispose() {
    _threshold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stations = ref.watch(adminStationsProvider).value ?? const <Station>[];
    final docs = ref.watch(adminStationDocsProvider).value ?? const {};
    final commissions = ref.watch(adminStationCommissionsProvider);
    final deliveredAsync = ref.watch(adminDeliveredOrdersProvider);
    final settlements =
        ref.watch(adminCollectionProvider('settlements')).value ?? const [];
    final config = ref.watch(adminDocProvider('config/commission')).value;
    final platformPct =
        ref.watch(adminPlatformConfigProvider).data['commissionRate'];
    final rule = _rule ?? (config?.str('rule').isNotEmpty == true
        ? config!.str('rule')
        : 'monthly');
    final limit = config?.number('threshold', 500) ?? 500;
    if (!_thresholdLoaded && config != null) {
      _threshold.text = limit.toStringAsFixed(0);
      _thresholdLoaded = true;
    }

    final fins = <_StationFin>[];
    for (final s in stations) {
      final c = commissions[s.id];
      final sales = c?.sales ?? 0;
      final collected = settlements
          .where((x) => x.str('stationId') == s.id)
          .fold<double>(0, (x, d) => x + d.number('amount'));
      if (sales <= 0 && collected <= 0) continue;
      final rate =
          resolveCommissionRate(docs[s.id]?.data['commissionRate'], platformPct);
      fins.add(_StationFin(
          s, sales, rate, c?.commission ?? 0, collected, limit));
    }

    final totalComm = fins.fold<double>(0, (x, f) => x + f.commission);
    final totalCollected = fins.fold<double>(0, (x, f) => x + f.collected);
    final totalDebt = fins.fold<double>(0, (x, f) => x + f.debt);
    final overdue = fins.where((f) => f.status == _FinStatus.overdue).length;

    final list = fins.where((f) {
      if (_filter != _FinStatus.all && f.status != _filter) return false;
      return _q.trim().isEmpty || f.station.name.contains(_q.trim());
    }).toList()
      ..sort((a, b) => b.debt.compareTo(a.debt));

    return AdminPage(
      title: 'العمولات والديون',
      subtitle: deliveredAsync.hasValue
          ? 'من كل الطلبات الموصّلة (${deliveredAsync.value!.length} طلب)'
          : 'جارٍ تحميل كل الطلبات الموصّلة…',
      body: PagedList<_StationFin>(
        items: list,
        idOf: (f) => f.station.id,
        resetKey: (_q, _filter),
        spacing: 10,
        bottomExtra: 28,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        empty: const AdminEmptyLine('لا بيانات مالية بعد'),
        itemBuilder: (_, f) => _FinCard(fin: f),
        header: [
        AdminKpiGrid(children: [
          AdminKpi(
              icon: Icons.calculate_rounded,
              value: adminMoney(totalComm),
              label: 'إجمالي العمولات'),
          AdminKpi(
              icon: Icons.task_alt_rounded,
              value: adminMoney(totalCollected),
              label: 'عمولات محصّلة',
              color: AppColors.success),
          AdminKpi(
              icon: Icons.schedule_rounded,
              value: adminMoney(totalDebt),
              label: 'مديونيات مستحقة',
              color: AppColors.danger),
          AdminKpi(
              icon: Icons.warning_amber_rounded,
              value: '$overdue محطة',
              label: 'تسويات متأخرة',
              color: AppColors.warning),
        ]),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.navy,
            borderRadius: AppRadius.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('⚖️ قاعدة التسوية',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              for (final (key, title, sub) in _rules)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: key == rule
                        ? Colors.white.withValues(alpha: 0.16)
                        : Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => _rule = key),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Row(children: [
                          Icon(
                            key == rule
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(title,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600)),
                                Text(sub,
                                    style: const TextStyle(
                                        color: Colors.white70, fontSize: 12)),
                              ],
                            ),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              TextField(
                controller: _threshold,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))
                ],
                decoration: const InputDecoration(
                  labelText: 'حد المديونية للتأخر (د.أ)',
                ),
              ),
              const SizedBox(height: 10),
              ElevatedButton(
                onPressed: () => runAdminAction(
                  context,
                  () => ref.read(adminRepositoryProvider)!.merge(
                    'config/commission',
                    {
                      'rule': rule,
                      'threshold': double.tryParse(_threshold.text) ?? 500,
                    },
                  ),
                  success: 'حُفظت قاعدة التسوية',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.navy,
                ),
                child: const Text('حفظ القاعدة'),
              ),
            ],
          ),
        ),
        const SectionHeader(title: 'المحطات'),
        AdminSearchField(
            hint: 'ابحث باسم المحطة',
            value: _q,
            onChanged: (v) => setState(() => _q = v)),
        const SizedBox(height: 10),
        AdminFilterChips<_FinStatus>(
          options: const [
            (_FinStatus.all, 'الكل'),
            (_FinStatus.overdue, 'متأخرة'),
            (_FinStatus.active, 'نشطة'),
            (_FinStatus.collected, 'تم التحصيل'),
          ],
          selected: _filter,
          onSelected: (f) => setState(() => _filter = f),
        ),
        const SizedBox(height: 10),
        ],
      ),
    );
  }
}

class _FinCard extends ConsumerWidget {
  const _FinCard({required this.fin});
  final _StationFin fin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = fin.station;
    final badge = switch (fin.status) {
      _FinStatus.overdue =>
        const StatusBadge(label: 'متأخر', tone: BadgeTone.danger),
      _FinStatus.collected =>
        const StatusBadge(label: 'تم التحصيل', tone: BadgeTone.success),
      _ => const StatusBadge(label: 'نشط', tone: BadgeTone.neutral),
    };
    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: () => pushAdmin(context, AdminStationDetailScreen(stationId: s.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: Text(s.name,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700)),
            ),
            badge,
          ]),
          const SizedBox(height: 8),
          AdminInfoRow('المبيعات المُسلّمة', adminMoney(fin.sales)),
          AdminInfoRow('العمولة (${(fin.rate * 100).round()}%)',
              adminMoney(fin.commission)),
          AdminInfoRow('المحصّل', adminMoney(fin.collected)),
          AdminInfoRow('المديونية', adminMoney(fin.debt),
              valueColor: fin.debt > 0 ? AppColors.dangerInk : null),
          if (fin.debt > 0) ...[
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () => runAdminAction(
                context,
                () => ref.read(adminRepositoryProvider)!.add('settlements', {
                  'stationId': s.id,
                  'ownerId': s.ownerId,
                  'stationName': s.name,
                  'amount': fin.debt,
                  'note': 'تسوية يدوية من التطبيق',
                  'collectedAt': AdminRepository.serverTime,
                }),
                success: 'سُجّل التحصيل',
                confirmTitle: 'تأكيد تحصيل ${adminMoney(fin.debt)}؟',
                confirmMessage: 'من ${s.name}',
                confirmIcon: Icons.payments_rounded,
              ),
              icon: const Icon(Icons.payments_rounded, size: 18),
              label: const Text('تسجيل التحصيل'),
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44)),
            ),
          ],
        ],
      ),
    );
  }
}
