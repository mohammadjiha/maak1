import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/ds.dart';
import '../../../stations/domain/station.dart';
import '../../application/admin_providers.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_doc.dart';
import '../admin_nav.dart';
import '../widgets/admin_ui.dart';

const kPlanFeatures = [
  'دعم في متواصل 24/7',
  'تقارير استهلاك يومية',
  'تنبيهات عبر البريد و SMS',
  'نقطة توزيع دعم فني',
  'أولوية في الظهور',
];

String subStatus(AdminDoc s) {
  if (s.str('status').isNotEmpty) return s.str('status');
  final e = s.date('expiresAt');
  if (e == null) return 'active';
  final days = e.difference(DateTime.now()).inHours / 24;
  if (days < 0) return 'overdue';
  if (days <= 7) return 'expiring';
  return 'active';
}

StatusBadge subBadge(String status) => switch (status) {
      'pending' =>
        const StatusBadge(label: 'بانتظار التفعيل', tone: BadgeTone.water),
      'expiring' =>
        const StatusBadge(label: 'تنتهي قريباً', tone: BadgeTone.warning),
      'grace' => const StatusBadge(label: 'فترة سماح', tone: BadgeTone.warning),
      'suspended' => const StatusBadge(label: 'موقوف', tone: BadgeTone.danger),
      'overdue' => const StatusBadge(label: 'متأخر', tone: BadgeTone.danger),
      _ => const StatusBadge(label: 'نشط', tone: BadgeTone.success),
    };

/// حقول تفعيل طلب اشتراك مدفوع بعد أن يستلم المشرف الدفع: المدة تبدأ من
/// لحظة التفعيل لا من لحظة الطلب.
Map<String, dynamic> activationFields(AdminDoc s, DateTime now) {
  final months = s.number('durationMonths', 1).round().clamp(1, 36);
  return {
    'status': 'active',
    'activatedAt': AdminRepository.serverTime,
    'expiresAt': DateTime(now.year, now.month + months, now.day),
  };
}

/// باقات أصحاب المحطات واشتراكاتهم.
class AdminPlansScreen extends ConsumerWidget {
  const AdminPlansScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(adminCollectionProvider('plans')).value ?? const [];
    final subsAsync = ref.watch(adminCollectionProvider('subscriptions'));
    final subs = subsAsync.value ?? const <AdminDoc>[];
    final stations = ref.watch(adminStationsProvider).value ?? const <Station>[];
    final repo = ref.read(adminRepositoryProvider)!;

    // الاسم الحالي للمحطة أولاً (لو غيّرته بعد الاشتراك)، ثم المحفوظ فيه.
    String stationName(AdminDoc s) {
      final st = stations.where((x) => x.id == s.str('stationId')).firstOrNull;
      if (st != null && st.name.isNotEmpty) return st.name;
      return s.str('stationName').isEmpty ? 'محطة' : s.str('stationName');
    }

    int count(String st) => subs.where((s) => subStatus(s) == st).length;
    final overdue = subs
        .where((s) => const ['overdue', 'suspended', 'grace'].contains(subStatus(s)))
        .toList();
    final recent = [...subs]..sort((a, b) =>
        (b.date('expiresAt') ?? DateTime(0)).compareTo(a.date('expiresAt') ?? DateTime(0)));

    return AdminPage(
      title: 'الباقات والاشتراكات',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => pushAdmin(context, const AdminPlanFormScreen()),
        icon: const Icon(Icons.add_rounded),
        label: const Text('باقة جديدة',
            style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: adminPagedBody<AdminDoc>(
        async: subsAsync,
        items: recent,
        idOf: (s) => s.id,
        bottomExtra: 96,
        header: [
        AdminKpiGrid(children: [
          AdminKpi(
              icon: Icons.task_alt_rounded,
              value: '${count('active')}',
              label: 'اشتراكات نشطة',
              color: AppColors.success),
          AdminKpi(
              icon: Icons.schedule_rounded,
              value: '${count('expiring')}',
              label: 'تنتهي قريباً'),
          AdminKpi(
              icon: Icons.flag_rounded,
              value: '${count('grace')}',
              label: 'في فترة السماح',
              color: AppColors.warning),
          AdminKpi(
              icon: Icons.block_rounded,
              value: '${count('suspended') + count('overdue')}',
              label: 'موقوفة / متأخرة',
              color: AppColors.danger),
        ]),
        const SectionHeader(title: 'باقات الخدمات'),
        if (plans.isEmpty) ...[
          const AdminEmptyLine('لا توجد باقات بعد',
              icon: Icons.workspace_premium_outlined),
          OutlinedButton.icon(
            onPressed: () => runAdminAction(
              context,
              () async {
                for (final p in _defaultPlans) {
                  await repo.add('plans', {
                    ...p,
                    'createdAt': AdminRepository.serverTime,
                  });
                }
              },
              success: 'أُنشئت الباقات الافتراضية',
              confirmTitle: 'إنشاء 3 باقات افتراضية؟',
              confirmMessage: 'الأساسية، المحترفين، والذهبية — تقدر تعدّلها لاحقاً.',
              confirmIcon: Icons.auto_awesome_rounded,
            ),
            icon: const Icon(Icons.auto_awesome_rounded),
            label: const Text('إنشاء الباقات الافتراضية'),
          ),
        ] else
          for (final p in plans)
            _PlanCard(
              plan: p,
              subscribers: subs.where((s) => s.str('planId') == p.id).length,
            ),
        SectionHeader(
          title: 'اشتراكات متأخرة',
          actionLabel: overdue.isEmpty ? null : '${overdue.length} إخطار',
        ),
        if (overdue.isEmpty)
          const AdminEmptyLine('لا اشتراكات متأخرة 🎉',
              icon: Icons.celebration_outlined)
        else
          for (final s in overdue)
            AdminListTile(
              leading: const IconSquare(Icons.warning_amber_rounded,
                  color: AppColors.danger),
              title: stationName(s),
              subtitle:
                  '${s.str('planName')} · استحقاق ${adminDate(s.date('expiresAt'))}'
                  '${s.date('lastReminderAt') == null ? '' : ' · نُبّه ${adminAgo(s.date('lastReminderAt'))}'}',
              trailing: TextButton(
                onPressed: () => runAdminAction(
                  context,
                  () => repo.merge('subscriptions/${s.id}',
                      {'lastReminderAt': AdminRepository.serverTime}),
                  success: 'أُرسل تنبيه التجديد للمحطة',
                ),
                child: const Text('تنبيه'),
              ),
            ),
        const SectionHeader(title: 'كل الاشتراكات'),
        ],
        empty: const AdminEmptyLine('لا اشتراكات بعد'),
        itemBuilder: (_, s) => AdminListTile(
          leading: const IconSquare(Icons.workspace_premium_rounded),
          title: stationName(s),
          subtitle:
              '${s.str('planName')} · ${adminMoney(s.number('price'))} · ينتهي ${adminDate(s.date('expiresAt'))}',
          trailing: subStatus(s) == 'pending'
              ? TextButton(
                  onPressed: () => runAdminAction(
                    context,
                    () => repo.merge(
                        'subscriptions/${s.id}', activationFields(s, DateTime.now())),
                    confirmTitle: 'تفعيل الاشتراك',
                    confirmMessage:
                        'تفعيل ${s.str('planName')} لـ ${stationName(s)}؟ '
                        'فعّله بعد استلام ${adminMoney(s.number('price'))} فقط.',
                    confirmLabel: 'تفعيل',
                    success: 'تم تفعيل الاشتراك',
                  ),
                  child: const Text('تفعيل'),
                )
              : subBadge(subStatus(s)),
        ),
        action: adminDeleteAction<AdminDoc>(
          repo,
          one: 'الاشتراك',
          many: 'اشتراكات',
          pathOf: (s) => 'subscriptions/${s.id}',
          warning: 'تفقد المحطة باقتها الحالية.',
        ),
      ),
    );
  }
}

class _PlanCard extends ConsumerWidget {
  const _PlanCard({required this.plan, required this.subscribers});
  final AdminDoc plan;
  final int subscribers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(adminRepositoryProvider)!;
    final active = plan.flag('active', fallback: true);
    return AppCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      onTap: () => pushAdmin(context, AdminPlanFormScreen(plan: plan)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            const IconSquare(Icons.workspace_premium_rounded),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(plan.str('name'),
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                  Text(
                      '${adminMoney(plan.number('price'))} / ${plan.number('durationMonths', 1).round()} شهر · $subscribers محطة',
                      style: const TextStyle(
                          fontSize: 12.5, color: AppColors.textSecondary)),
                ],
              ),
            ),
            StatusBadge(
                label: active ? 'نشطة' : 'موقوفة',
                tone: active ? BadgeTone.success : BadgeTone.neutral),
          ]),
          if (plan.strings('features').isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final f in plan.strings('features'))
                StatusBadge(label: f, tone: BadgeTone.water),
            ]),
          ],
          const SizedBox(height: 6),
          Row(children: [
            TextButton.icon(
              onPressed: () => runAdminAction(
                context,
                () => repo.merge('plans/${plan.id}', {'active': !active}),
                success: active ? 'أُوقفت الباقة' : 'فُعّلت الباقة',
              ),
              icon: Icon(active ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 18),
              label: Text(active ? 'إيقاف' : 'تفعيل'),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: () => runAdminAction(
                context,
                () => repo.delete('plans/${plan.id}'),
                success: 'حُذفت الباقة',
                confirmTitle: 'حذف الباقة؟',
                confirmMessage: plan.str('name'),
                destructive: true,
                confirmIcon: Icons.delete_outline_rounded,
              ),
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              label: const Text('حذف'),
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            ),
          ]),
        ],
      ),
    );
  }
}

const _defaultPlans = [
  {
    'name': 'الباقة الأساسية',
    'description': 'مناسبة للمحطات الناشئة.',
    'price': 150,
    'durationMonths': 1,
    'graceDays': 3,
    'autoRenew': false,
    'features': ['دعم في متواصل 24/7', 'نقطة توزيع دعم فني'],
    'active': true,
  },
  {
    'name': 'باقة المحترفين',
    'description': 'للمحطات المتوسطة ذات الطلبات المتزايدة.',
    'price': 450,
    'durationMonths': 3,
    'graceDays': 5,
    'autoRenew': true,
    'features': [
      'دعم في متواصل 24/7',
      'تقارير استهلاك يومية',
      'أولوية في الظهور'
    ],
    'active': true,
  },
  {
    'name': 'الباقة الذهبية',
    'description': 'أعلى مستوى خدمة وأولوية VIP.',
    'price': 1200,
    'durationMonths': 12,
    'graceDays': 10,
    'autoRenew': true,
    'features': [
      'دعم في متواصل 24/7',
      'تقارير استهلاك يومية',
      'تنبيهات عبر البريد و SMS',
      'أولوية في الظهور'
    ],
    'active': true,
  },
];

/// إنشاء/تعديل باقة.
class AdminPlanFormScreen extends ConsumerStatefulWidget {
  const AdminPlanFormScreen({super.key, this.plan});
  final AdminDoc? plan;

  @override
  ConsumerState<AdminPlanFormScreen> createState() =>
      _AdminPlanFormScreenState();
}

class _AdminPlanFormScreenState extends ConsumerState<AdminPlanFormScreen> {
  late final _name = TextEditingController(text: widget.plan?.str('name'));
  late final _desc =
      TextEditingController(text: widget.plan?.str('description'));
  late final _price = TextEditingController(
      text: widget.plan == null ? '' : widget.plan!.number('price').toString());
  late final _duration = TextEditingController(
      text: '${widget.plan?.number('durationMonths', 1).round() ?? 1}');
  late final _grace = TextEditingController(
      text: '${widget.plan?.number('graceDays', 3).round() ?? 3}');
  late bool _autoRenew = widget.plan?.flag('autoRenew') ?? false;
  late final Set<String> _features = {...?widget.plan?.strings('features')};
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _desc, _price, _duration, _grace]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      await runAdminAction(context, () async {
        throw Exception('أدخل اسم الباقة.');
      });
      return;
    }
    final data = {
      'name': _name.text.trim(),
      'description': _desc.text.trim(),
      'price': double.tryParse(_price.text) ?? 0,
      'durationMonths': int.tryParse(_duration.text) ?? 1,
      'graceDays': int.tryParse(_grace.text) ?? 0,
      'autoRenew': _autoRenew,
      'features': _features.toList(),
      'active': widget.plan?.flag('active', fallback: true) ?? true,
      'updatedAt': AdminRepository.serverTime,
    };
    setState(() => _saving = true);
    final repo = ref.read(adminRepositoryProvider)!;
    final ok = await runAdminAction(
      context,
      () => widget.plan == null
          ? repo.add('plans', {...data, 'createdAt': AdminRepository.serverTime})
          : repo.merge('plans/${widget.plan!.id}', data),
      success: 'حُفظت الباقة',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final digits = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))];
    return AdminPage(
      title: widget.plan == null ? 'باقة جديدة' : 'تعديل الباقة',
      subtitle: 'تظهر لأصحاب المحطات فور الحفظ',
      bottom: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: ElevatedButton(
          onPressed: _saving ? null : _save,
          child: const Text('حفظ الباقة'),
        ),
      ),
      children: [
        AdminPanel(
          title: 'بيانات الباقة',
          child: Column(children: [
            TextField(
                controller: _name,
                decoration: const InputDecoration(
                    labelText: 'اسم الباقة', hintText: 'مثال: الباقة الذهبية')),
            const SizedBox(height: 12),
            TextField(
                controller: _desc,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'الوصف')),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextField(
                    controller: _price,
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                    decoration:
                        const InputDecoration(labelText: 'السعر (د.أ)')),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                    controller: _duration,
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                    decoration:
                        const InputDecoration(labelText: 'المدة (أشهر)')),
              ),
            ]),
            const SizedBox(height: 12),
            TextField(
                controller: _grace,
                keyboardType: TextInputType.number,
                inputFormatters: digits,
                decoration:
                    const InputDecoration(labelText: 'فترة السماح (أيام)')),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('تجديد تلقائي عند انتهاء المدة'),
              value: _autoRenew,
              onChanged: (v) => setState(() => _autoRenew = v),
            ),
          ]),
        ),
        AdminPanel(
          title: 'المميزات',
          child: Column(children: [
            for (final f in kPlanFeatures)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(f),
                value: _features.contains(f),
                onChanged: (v) => setState(() =>
                    v == true ? _features.add(f) : _features.remove(f)),
              ),
          ]),
        ),
      ],
    );
  }
}
