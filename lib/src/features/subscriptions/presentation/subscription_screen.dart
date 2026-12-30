import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../application/subscription_providers.dart';
import '../domain/plan.dart';

/// شاشة الباقات لصاحب المحطة: يرى باقته الحالية والباقات المتاحة ويشترك.
class SubscriptionScreen extends ConsumerWidget {
  const SubscriptionScreen({super.key});

  String _money(double v) => '${v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1)} د.أ';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(plansProvider);
    final current = ref.watch(mySubscriptionProvider).value;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('الباقات والاشتراك'), centerTitle: true),
      body: plans.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('تعذّر التحميل: $e')),
        data: (list) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (current != null) _currentCard(current),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 60),
                child: Center(
                  child: Text('لا توجد باقات متاحة حالياً',
                      style: TextStyle(color: AppColors.textSecondary)),
                ),
              ),
            for (final p in list)
              _PlanCard(
                plan: p,
                isCurrent: current?.planId == p.id && current!.isActive,
                isPending: current?.planId == p.id && current!.isPending,
                money: _money,
              ),
          ],
        ),
      ),
    );
  }

  Widget _currentCard(Subscription s) => Container(
        margin: const EdgeInsets.only(bottom: 20),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
              colors: [AppColors.primary, AppColors.primaryDark]),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('باقتك الحالية',
                    style: TextStyle(color: Colors.white70, fontSize: 13)),
                if (s.isTrial) ...[
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text('مجانية من إدارة غيث 🎁',
                        style: TextStyle(color: Colors.white, fontSize: 12)),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 4),
            Text(s.planName,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.schedule, color: Colors.white70, size: 16),
                const SizedBox(width: 6),
                Text(
                  s.isPending
                      ? 'بانتظار تفعيل الإدارة بعد الدفع'
                      : s.expiresAt == null
                      ? 'اشتراك مفتوح'
                      : s.daysLeft >= 0
                          ? 'يتبقّى ${s.daysLeft} يوماً'
                          : 'منتهٍ — يرجى التجديد',
                  style: const TextStyle(color: Colors.white),
                ),
              ],
            ),
          ],
        ),
      );
}

class _PlanCard extends ConsumerWidget {
  const _PlanCard({
    required this.plan,
    required this.isCurrent,
    required this.money,
    this.isPending = false,
  });

  final Plan plan;
  final bool isCurrent;

  /// طلب اشتراك في هذه الباقة ينتظر تفعيل الإدارة: لا يُرسل طلب ثانٍ.
  final bool isPending;
  final String Function(double) money;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(subscribeProvider).isLoading;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: isCurrent ? AppColors.primary : AppColors.border,
            width: isCurrent ? 2 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(plan.name,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700)),
              const Spacer(),
              Text(money(plan.price),
                  style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary)),
            ],
          ),
          Text('لمدة ${plan.durationMonths} شهر',
              style: const TextStyle(
                  color: AppColors.textSecondary, fontSize: 12)),
          if (plan.description.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(plan.description,
                style: const TextStyle(height: 1.5)),
          ],
          const SizedBox(height: 12),
          for (final f in plan.features)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  const Icon(Icons.check_circle,
                      color: AppColors.successInk, size: 18),
                  const SizedBox(width: 8),
                  Expanded(child: Text(f)),
                ],
              ),
            ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton(
              onPressed: (isCurrent || isPending || busy)
                  ? null
                  : () async {
                      final ok = await ref
                          .read(subscribeProvider.notifier)
                          .subscribe(plan);
                      if (context.mounted) {
                        showAppSnack(
                          context,
                          !ok
                              ? 'تعذّر الاشتراك، حاول ثانية.'
                              : plan.price > 0
                              ? 'أُرسل طلب الاشتراك في ${plan.name}، وتفعّله الإدارة بعد الدفع'
                              : 'تم الاشتراك في ${plan.name} ✅',
                          type: ok ? SnackType.success : SnackType.error,
                        );
                      }
                    },
              child: Text(isCurrent
                  ? 'باقتك الحالية'
                  : isPending
                  ? 'بانتظار التفعيل'
                  : 'اشترك الآن'),
            ),
          ),
        ],
      ),
    );
  }
}
