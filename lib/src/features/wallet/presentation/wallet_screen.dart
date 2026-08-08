import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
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

/// عرض رسالة موحّدة للأزرار المعطّلة مؤقتاً (وضع القراءة فقط).
void _comingSoon(BuildContext context) {
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('ستتوفر هذه الخدمة قريباً')),
  );
}

class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final walletAsync = ref.watch(currentWalletProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('المحفظة والاشتراكات',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.notifications_none_outlined,
              color: AppColors.navy),
          onPressed: () {},
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.menu, color: AppColors.navy),
            onPressed: () {},
          ),
        ],
      ),
      body: walletAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _WalletError(
          onRetry: () => ref.invalidate(currentWalletProvider),
        ),
        data: (wallet) {
          if (wallet == null) return const _WalletEmpty();
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                _BalanceCard(wallet: wallet),
                const SizedBox(height: 16),
                const _OperationsGrid(),
                const SizedBox(height: 16),
                if (wallet.subscription != null)
                  _SubscriptionCard(subscription: wallet.subscription!),
                if (wallet.subscription != null) const SizedBox(height: 16),
                _DuesCard(dues: wallet.dues),
                const SizedBox(height: 16),
                _PaymentMethodsCard(methods: wallet.paymentMethods),
                const SizedBox(height: 32),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _WalletError extends StatelessWidget {
  const _WalletError({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.cloud_off, size: 56, color: Colors.grey),
            const SizedBox(height: 16),
            const Text('تعذّر تحميل المحفظة',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text('تحقّق من اتصالك بالإنترنت ثم أعد المحاولة.',
                style: TextStyle(color: Colors.grey)),
            const SizedBox(height: 20),
            ElevatedButton(
                onPressed: onRetry, child: const Text('إعادة المحاولة')),
          ],
        ),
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok ? 'تم تفعيل محفظتك' : 'تعذّر التفعيل، حاول مجدداً'),
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.account_balance_wallet_outlined,
                size: 56, color: Colors.grey),
            const SizedBox(height: 16),
            const Text('لا توجد محفظة بعد',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text('فعّل محفظتك لتبدأ بإدارة رصيدك ومدفوعاتك.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey)),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: busy ? null : activate,
                icon: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.account_balance_wallet,
                        color: Colors.white),
                label: Text(busy ? 'جارٍ التفعيل...' : 'تفعيل محفظتي',
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.wallet});
  final WalletAccount wallet;

  @override
  Widget build(BuildContext context) {
    final last = wallet.lastTransactionAmount;
    final lastText = '${last >= 0 ? '+' : ''}${_money(last)}';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.navy, AppColors.navy.withValues(alpha: 0.85)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.copy, color: Colors.white70, size: 14),
                    const SizedBox(width: 6),
                    Text(
                      'ID: ${wallet.publicId}',
                      style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text('الرصيد المتاح',
                      style: TextStyle(color: Colors.white70, fontSize: 12)),
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(_money(wallet.balance),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(width: 4),
                      const Text(kCurrencySymbol,
                          style:
                              TextStyle(color: Colors.white, fontSize: 12)),
                    ],
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _MiniStat(label: 'رصيد معلق', value: _money(wallet.pendingBalance)),
              Container(
                  width: 1,
                  height: 30,
                  color: Colors.white.withValues(alpha: 0.2)),
              _MiniStat(label: 'آخر عملية', value: lastText, alignEnd: true),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(
      {required this.label, required this.value, this.alignEnd = false});
  final String label;
  final String value;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(color: Colors.white70, fontSize: 12)),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(value,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold)),
            const SizedBox(width: 2),
            const Text(kCurrencySymbol,
                style: TextStyle(color: Colors.white, fontSize: 10)),
          ],
        ),
      ],
    );
  }
}

class _OperationsGrid extends StatelessWidget {
  const _OperationsGrid();

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 2.2,
      children: [
        _OperationCard(
            title: 'إضافة رصيد',
            icon: Icons.add_card,
            onTap: () => showWalletAmountSheet(context, deposit: true)),
        _OperationCard(
            title: 'سحب',
            icon: Icons.account_balance_outlined,
            onTap: () => showWalletAmountSheet(context, deposit: false)),
        _OperationCard(
            title: 'تحويل',
            icon: Icons.swap_horiz,
            onTap: () => _comingSoon(context)),
        _OperationCard(
            title: 'سجل العمليات',
            icon: Icons.history,
            onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                      builder: (_) => const WalletTransactionsScreen()),
                )),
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: AppColors.primaryDark, size: 20),
            ),
            const SizedBox(height: 6),
            Text(title,
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.navy)),
          ],
        ),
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
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline,
                        color: Colors.red.shade400, size: 14),
                    const SizedBox(width: 4),
                    Text('$days أيام متبقية',
                        style: TextStyle(
                            color: Colors.red.shade400,
                            fontSize: 10,
                            fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
              Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text('الاشتراك الحالي',
                          style:
                              TextStyle(color: Colors.grey, fontSize: 10)),
                      Text(subscription.planName,
                          style: const TextStyle(
                              color: AppColors.navy,
                              fontSize: 12,
                              fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.navy,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child:
                        const Icon(Icons.star, color: Colors.amber, size: 18),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          _SubscriptionDetailRow(
              label: 'السعر الشهري',
              value: '${_money(subscription.monthlyPrice)} $kCurrencySymbol / شهر'),
          const SizedBox(height: 8),
          _SubscriptionDetailRow(
              label: 'تاريخ الانتهاء', value: _date(subscription.expiresAt)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Switch(
                  value: subscription.autoRenew,
                  onChanged: (_) => _comingSoon(context),
                  activeColor: AppColors.primaryDark,
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text('التجديد التلقائي',
                        style: TextStyle(color: Colors.grey, fontSize: 11)),
                    Text(subscription.autoRenew ? 'مفعل' : 'متوقف',
                        style: const TextStyle(
                            color: AppColors.navy,
                            fontSize: 12,
                            fontWeight: FontWeight.bold)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 45,
            child: ElevatedButton(
              onPressed: () => _comingSoon(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryDark,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                elevation: 0,
              ),
              child: const Text('تجديد الاشتراك',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 45,
            child: OutlinedButton(
              onPressed: () => _comingSoon(context),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.primaryDark),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              child: const Text('تغيير الباقة',
                  style: TextStyle(
                      color: AppColors.primaryDark,
                      fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }
}

class _SubscriptionDetailRow extends StatelessWidget {
  const _SubscriptionDetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(value,
              style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 12,
                  fontWeight: FontWeight.bold)),
          Text(label,
              style: const TextStyle(color: Colors.grey, fontSize: 11)),
        ],
      ),
    );
  }
}

class _DuesCard extends StatelessWidget {
  const _DuesCard({required this.dues});
  final Dues dues;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const Text('العمولات والمستحقات',
              style: TextStyle(
                  color: AppColors.navy,
                  fontSize: 14,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('موعد التسوية القادم',
                      style: TextStyle(color: Colors.grey, fontSize: 10)),
                  Text(_date(dues.nextSettlementAt),
                      style: const TextStyle(
                          color: AppColors.navy,
                          fontSize: 12,
                          fontWeight: FontWeight.bold)),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text('المديونية الحالية',
                      style: TextStyle(color: Colors.grey, fontSize: 10)),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(_money(dues.currentDebt),
                          style: TextStyle(
                              color: Colors.red.shade400,
                              fontSize: 14,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(width: 4),
                      Text(kCurrencySymbol,
                          style: TextStyle(
                              color: Colors.red.shade400, fontSize: 10)),
                    ],
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: dues.progress,
              backgroundColor: Colors.blue.shade50,
              valueColor:
                  const AlwaysStoppedAnimation<Color>(AppColors.primaryDark),
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'بلغت ${_money(dues.currentDebt)} من أصل ${_money(dues.suspensionLimit)} $kCurrencySymbol (حد التوقف المؤقت)',
            style: const TextStyle(color: Colors.grey, fontSize: 10),
            textAlign: TextAlign.right,
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 45,
            child: ElevatedButton.icon(
              onPressed: () => _comingSoon(context),
              icon: const Icon(Icons.payments_outlined,
                  color: Colors.white, size: 18),
              label: const Text('تسديد المستحقات',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                elevation: 0,
              ),
            ),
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
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const Text('وسائل الدفع المحفوظة',
              style: TextStyle(
                  color: AppColors.navy,
                  fontSize: 14,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          if (methods.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('لا توجد وسائل دفع محفوظة',
                  style: TextStyle(color: Colors.grey, fontSize: 12)),
            )
          else
            for (final method in methods) ...[
              _PaymentMethodRow(method: method),
              const SizedBox(height: 8),
            ],
          const SizedBox(height: 8),
          Center(
            child: TextButton.icon(
              onPressed: () => _comingSoon(context),
              icon: const Icon(Icons.add,
                  color: AppColors.primaryDark, size: 16),
              label: const Text('إضافة وسيلة دفع جديدة',
                  style: TextStyle(
                      color: AppColors.primaryDark,
                      fontSize: 12,
                      fontWeight: FontWeight.bold)),
            ),
          ),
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
        ? Icons.account_balance
        : Icons.credit_card;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDefault
            ? AppColors.primary.withValues(alpha: 0.05)
            : AppColors.background,
        borderRadius: BorderRadius.circular(8),
        border: isDefault
            ? Border.all(color: AppColors.primary.withValues(alpha: 0.2))
            : null,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(
            isDefault ? Icons.check_circle : Icons.circle_outlined,
            color: isDefault ? AppColors.primaryDark : Colors.grey.shade400,
            size: 20,
          ),
          const Spacer(),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(method.title,
                  style: TextStyle(
                      color: isDefault ? AppColors.navy : Colors.grey,
                      fontSize: 12,
                      fontWeight:
                          isDefault ? FontWeight.bold : FontWeight.normal)),
              Text(method.subtitle,
                  style: TextStyle(
                      color: isDefault
                          ? Colors.grey.shade600
                          : Colors.grey.shade500,
                      fontSize: 10)),
            ],
          ),
          const SizedBox(width: 12),
          Container(
            width: 32,
            height: 24,
            decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Colors.grey.shade300)),
            child: Center(
                child: Icon(icon,
                    size: 14,
                    color:
                        isDefault ? AppColors.primary : Colors.grey)),
          ),
        ],
      ),
    );
  }
}
