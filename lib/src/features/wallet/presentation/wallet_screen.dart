import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_errors.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/ds.dart';
import '../../../core/ui/skeletons.dart';
import '../../subscriptions/application/owner_finance_providers.dart';
import '../../subscriptions/presentation/owner_finance_screen.dart';
import '../../subscriptions/presentation/subscription_screen.dart';
import '../../alerts/presentation/alerts_bell_button.dart';
import '../application/wallet_providers.dart';
import '../domain/wallet_account.dart';
import 'wallet_amount_sheet.dart';
import 'wallet_transactions_screen.dart';

/// تنسيق المبلغ بفواصل الآلاف وخانتين عشريتين، متبوعاً برمز العملة.
String _money(double value) {
  final negative = value < 0;
  final parts = value.abs().toStringAsFixed(2).split('.');
  final digits = parts[0];
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return '${negative ? '-' : ''}$buffer.${parts[1]}';
}

String _date(DateTime? d) {
  if (d == null) return '—';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}/${two(d.month)}/${two(d.day)}';
}

/// محفظة صاحب المحطة: الرصيد، الإيداع والسحب والسجل، الباقة، والمستحقات.
/// كل زر هنا يعمل فعلاً — لا أزرار «قريباً».
class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final walletAsync = ref.watch(currentWalletProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('المحفظة'),
        actions: const [AlertsBellButton(), SizedBox(width: 8)],
      ),
      body: walletAsync.when(
        loading: () => const SkeletonList(count: 3),
        error: (error, _) => AppErrorView(
          error: error,
          title: 'تعذّر تحميل المحفظة',
          onRetry: () => ref.invalidate(currentWalletProvider),
        ),
        data: (wallet) {
          if (wallet == null) return const _WalletEmpty();
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(currentWalletProvider),
            child: ListView(
              padding:
                  EdgeInsets.fromLTRB(16, 4, 16, listBottomPadding(context, 28)),
              children: [
                _BalanceCard(wallet: wallet),
                const _PendingRequestsBanner(),
                const SizedBox(height: 14),
                const _OperationsRow(),
                if (wallet.subscription != null) ...[
                  const SectionHeader(title: 'الباقة'),
                  _SubscriptionCard(subscription: wallet.subscription!),
                ],
                SectionHeader(
                  title: 'العمولات والمستحقات',
                  actionLabel: 'التفاصيل',
                  onAction: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const OwnerFinanceScreen())),
                ),
                const _DuesCard(),
                if (wallet.paymentMethods.isNotEmpty) ...[
                  const SectionHeader(title: 'وسائل الدفع المحفوظة'),
                  _PaymentMethodsCard(methods: wallet.paymentMethods),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// يوضّح للمستخدم أن طلبات الإيداع/السحب بانتظار مراجعة الإدارة.
class _PendingRequestsBanner extends ConsumerWidget {
  const _PendingRequestsBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending =
        ref.watch(pendingWalletRequestsProvider).value ?? const [];
    if (pending.isEmpty) return const SizedBox.shrink();
    final total = pending.fold<double>(0, (s, r) => s + r.amount);
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: AppRadius.control,
      ),
      child: Row(
        children: [
          const Icon(Icons.hourglass_top_rounded,
              color: AppColors.warning, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${pending.length} طلب بانتظار مراجعة الإدارة '
              '(${_money(total)} $kCurrencySymbol)',
              style: const TextStyle(
                  fontSize: 13, height: 1.5, color: AppColors.warningInk),
            ),
          ),
        ],
      ),
    );
  }
}

class _WalletEmpty extends ConsumerWidget {
  const _WalletEmpty();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(createWalletProvider).isLoading;

    Future<void> activate() async {
      final ok = await ref.read(createWalletProvider.notifier).create();
      if (!context.mounted) return;
      showAppSnack(
        context,
        ok ? 'تم تفعيل محفظتك' : 'تعذّر التفعيل، حاول مجدداً',
        type: ok ? SnackType.success : SnackType.error,
      );
    }

    return EmptyState(
      icon: Icons.account_balance_wallet_outlined,
      title: 'لا توجد محفظة بعد',
      message: 'فعّل محفظتك لتبدأ بإدارة رصيدك ومدفوعاتك.',
      actionLabel: busy ? 'جارٍ التفعيل...' : 'تفعيل محفظتي',
      actionIcon: Icons.account_balance_wallet_rounded,
      onAction: busy ? null : activate,
    );
  }
}

class _BalanceCard extends ConsumerWidget {
  const _BalanceCard({required this.wallet});
  final WalletAccount wallet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // المعلّق = طلبات السحب بانتظار الإدارة: محجوزة من الرصيد فلا تُعدّ متاحة.
    // (طلبات الإيداع المعلّقة لا تدخل الرصيد قبل الموافقة، وتظهر في الشريط.)
    final held = wallet.pendingBalance +
        heldForWithdrawals(
            ref.watch(pendingWalletRequestsProvider).value ?? const []);
    final available = wallet.balance - held;
    final last = wallet.lastTransactionAmount;
    final lastText = '${last >= 0 ? '+' : ''}${_money(last)}';
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.navy, AppColors.primaryDark],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: AppRadius.card,
        boxShadow: AppShadows.primaryGlow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('الرصيد المتاح',
                  style: TextStyle(color: Colors.white70, fontSize: 13)),
              const Spacer(),
              // رقم المحفظة قابل للنسخ (للتحويلات وطلبات الدعم).
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: wallet.publicId));
                  showAppSnack(context, 'نُسخ رقم المحفظة',
                      type: SnackType.success);
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        wallet.publicId,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.copy_rounded,
                          color: Colors.white70, size: 14),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(_money(available < 0 ? 0 : available),
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      height: 1.1,
                      fontWeight: FontWeight.w700)),
              const SizedBox(width: 6),
              const Text(kCurrencySymbol,
                  style: TextStyle(color: Colors.white70, fontSize: 14)),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _MiniStat(
                      label: 'محجوز لطلبات سحب', value: _money(held)),
                ),
                Container(
                    width: 1,
                    height: 30,
                    color: Colors.white.withValues(alpha: 0.2)),
                const SizedBox(width: 14),
                Expanded(
                    child: _MiniStat(
                        label: 'آخر عملية',
                        value: last == 0 ? '—' : lastText,
                        currency: last != 0)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(
      {required this.label, required this.value, this.currency = true});
  final String label;
  final String value;
  final bool currency;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(color: Colors.white70, fontSize: 12)),
        const SizedBox(height: 2),
        Text(currency ? '$value $kCurrencySymbol' : value,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700)),
      ],
    );
  }
}

/// ثلاث عمليات فعلية: إيداع، سحب، السجل.
class _OperationsRow extends StatelessWidget {
  const _OperationsRow();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _OperationCard(
              title: 'إضافة رصيد',
              icon: Icons.add_card_rounded,
              onTap: () => showWalletAmountSheet(context, deposit: true)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _OperationCard(
              title: 'سحب',
              icon: Icons.account_balance_outlined,
              onTap: () => showWalletAmountSheet(context, deposit: false)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _OperationCard(
              title: 'السجل',
              icon: Icons.history_rounded,
              onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const WalletTransactionsScreen()),
                  )),
        ),
      ],
    );
  }
}

class _OperationCard extends StatelessWidget {
  const _OperationCard(
      {required this.title, required this.icon, required this.onTap});
  final String title;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
      child: Column(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.water50,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: AppColors.primary, size: 22),
          ),
          const SizedBox(height: 8),
          Text(title,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary)),
        ],
      ),
    );
  }
}

class _SubscriptionCard extends StatelessWidget {
  const _SubscriptionCard({required this.subscription});
  final Subscription subscription;

  @override
  Widget build(BuildContext context) {
    final days = subscription.daysRemaining;
    final soon = days <= 7;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: AppGradients.hero,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.workspace_premium_rounded,
                    color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('باقتك الحالية',
                        style: TextStyle(
                            color: AppColors.textSecondary, fontSize: 12)),
                    Text(subscription.planName,
                        style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              StatusBadge(
                label: subscription.isActive
                    ? '$days يوم متبقٍّ'
                    : 'منتهية',
                tone: !subscription.isActive
                    ? BadgeTone.danger
                    : soon
                        ? BadgeTone.warning
                        : BadgeTone.success,
                icon: Icons.schedule_rounded,
              ),
            ],
          ),
          const SizedBox(height: 14),
          _DetailRow(
              label: 'السعر الشهري',
              value: '${_money(subscription.monthlyPrice)} $kCurrencySymbol'),
          const SizedBox(height: 8),
          _DetailRow(
              label: 'تاريخ الانتهاء', value: _date(subscription.expiresAt)),
          const SizedBox(height: 8),
          _DetailRow(
              label: 'التجديد التلقائي',
              value: subscription.autoRenew ? 'مفعّل' : 'متوقف'),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const SubscriptionScreen())),
            icon: const Icon(Icons.autorenew_rounded, size: 19),
            label: Text(soon || !subscription.isActive
                ? 'تجديد أو تغيير الباقة'
                : 'إدارة الباقة'),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Text(label,
              style: const TextStyle(
                  color: AppColors.textSecondary, fontSize: 13)),
          const Spacer(),
          Text(value,
              style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// المستحقات بنفس حساب المشرف (العمولة على المبيعات المُسلَّمة ناقص ما
/// حُصّل)، فتطابق شاشة «التفاصيل» ولوحة الإدارة.
class _DuesCard extends ConsumerWidget {
  const _DuesCard();

  static String _nextLabel(OwnerFinance fin) {
    final next = fin.nextSettlement(DateTime.now());
    if (next != null) return _date(next);
    return switch (fin.rule) {
      'cycle10' => 'كل ١٠ أيام',
      _ => 'عند بلوغ الحد',
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fin = ref.watch(ownerFinanceProvider);
    // بيانات ناقصة (تحميل أو خطأ صلاحية/اتصال): لا نعرض «صفر مديونية».
    if (!fin.complete) {
      return const AppCard(
        padding: EdgeInsets.all(16),
        child: Text(
          'المديونية غير متاحة الآن: تعذّر تحميل الطلبات أو التسويات من '
          'الخادم. تحقق من الاتصال ثم أعد فتح المحفظة.',
          key: ValueKey('wallet-finance-incomplete'),
          style: TextStyle(fontSize: 12.5, height: 1.5),
        ),
      );
    }
    final hasDebt = fin.debt > 0.009;
    final danger = fin.progress >= 0.8;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('المديونية الحالية',
                        style: TextStyle(
                            color: AppColors.textSecondary, fontSize: 12.5)),
                    const SizedBox(height: 2),
                    Text('${_money(fin.debt)} $kCurrencySymbol',
                        style: TextStyle(
                            color: hasDebt
                                ? AppColors.dangerInk
                                : AppColors.successInk,
                            fontSize: 20,
                            fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text('التسوية القادمة',
                      style: TextStyle(
                          color: AppColors.textSecondary, fontSize: 12.5)),
                  const SizedBox(height: 2),
                  Text(_nextLabel(fin),
                      style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: fin.progress,
              backgroundColor: AppColors.water50,
              valueColor: AlwaysStoppedAnimation<Color>(
                  danger ? AppColors.danger : AppColors.primary),
              minHeight: 8,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            fin.commission <= 0
                ? 'عمولة المنصّة ${(fin.rate * 100).round()}% من مبيعاتك المُسلَّمة، وتظهر هنا مع أول طلب يُسلَّم.'
                : 'عمولة المنصّة ${(fin.rate * 100).round()}% من مبيعاتك المُسلَّمة. '
                    'بلغت ${_money(fin.debt)} من حد ${_money(fin.threshold)} $kCurrencySymbol — '
                    'عند بلوغ الحد تطلب الإدارة التسوية، وقد تُوقف المحطة مؤقتاً حتى السداد.',
            style: const TextStyle(
                color: AppColors.textSecondary, fontSize: 12, height: 1.5),
          ),
        ],
      ),
    );
  }
}

class _PaymentMethodsCard extends StatelessWidget {
  const _PaymentMethodsCard({required this.methods});
  final List<SavedPaymentMethod> methods;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          for (var i = 0; i < methods.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _PaymentMethodRow(method: methods[i]),
          ],
        ],
      ),
    );
  }
}

class _PaymentMethodRow extends StatelessWidget {
  const _PaymentMethodRow({required this.method});
  final SavedPaymentMethod method;

  @override
  Widget build(BuildContext context) {
    final isDefault = method.isDefault;
    final icon = method.kind == PaymentMethodKind.bank
        ? Icons.account_balance_rounded
        : Icons.credit_card_rounded;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDefault ? AppColors.water50 : AppColors.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon,
              size: 22,
              color: isDefault ? AppColors.primary : AppColors.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(method.title,
                    style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600)),
                Text(method.subtitle,
                    style: const TextStyle(
                        color: AppColors.textSecondary, fontSize: 12)),
              ],
            ),
          ),
          if (isDefault) const StatusBadge(label: 'الافتراضية'),
        ],
      ),
    );
  }
}
