import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/ds.dart';
import '../../home/presentation/customer_shell.dart';
import '../../stations/application/cart_providers.dart';
import '../../stations/application/station_providers.dart';
import '../../stations/presentation/my_carts_screen.dart';
import '../domain/order.dart';
import 'order_tracking_screen.dart';

class OrderSuccessDialog extends ConsumerWidget {
  const OrderSuccessDialog({
    super.key,
    required this.order,
  });

  final Order order;

  static void show(
    BuildContext context, {
    required Order order,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => OrderSuccessDialog(order: order),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // رقم الطلب الثابت الموحّد عبر كل الشاشات.
    final displayId = order.displayNumber;
    // وقت الوصول الفعلي الذي تعلنه المحطة، لا رقم ثابت.
    final station = ref.watch(stationProvider(order.stationId)).value;
    final eta = station != null && station.etaMinTo > 0
        ? '‎${station.etaMinFrom}-${station.etaMinTo} دقيقة'
        : 'حسب المحطة';

    final otherCarts = ref
        .watch(cartsOverviewProvider)
        .stationIds
        .where((id) => id != order.stationId)
        .length;

    void close(int tab) {
      ref.read(customerTabIndexProvider.notifier).select(tab);
      Navigator.of(context).popUntil((route) => route.isFirst);
    }

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).padding.bottom,
      ),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: AppIconButton(
                  icon: Icons.close_rounded,
                  tooltip: 'إغلاق',
                  onTap: () => close(1),
                ),
              ),
              // علامة نجاح «تنبثق» داخل قطرة مائية.
              Center(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.6, end: 1),
                  duration: const Duration(milliseconds: 520),
                  curve: Curves.elasticOut,
                  builder: (_, v, child) =>
                      Transform.scale(scale: v, child: child),
                  child: Container(
                    width: context.scale(112),
                    height: context.scale(112),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.water100,
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      width: context.scale(78),
                      height: context.scale(78),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: AppGradients.hero,
                        boxShadow: AppShadows.primaryGlow,
                      ),
                      child: const Icon(Icons.check_rounded,
                          color: Colors.white, size: 42),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'تم إرسال طلبك للمحطة بنجاح',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: context.scale(22),
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'محطة ${order.stationName} تراجع طلبك الآن، وبنبلّغك أول ما تقبله.',
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.6,
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              AppCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _DetailRow(
                      label: 'رقم الطلب',
                      value: displayId,
                      icon: Icons.receipt_long_outlined,
                      valueBold: true,
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Divider(height: 1),
                    ),
                    _DetailRow(
                      label: 'الوصول المتوقّع',
                      value: eta,
                      icon: Icons.schedule_rounded,
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Divider(height: 1),
                    ),
                    _DetailRow(
                      label: 'الدفع',
                      value: order.paymentMethod.label,
                      icon: Icons.payments_outlined,
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Divider(height: 1),
                    ),
                    _DetailRow(
                      label: 'الإجمالي',
                      value: '${order.total.toStringAsFixed(2)} د.أ',
                      icon: Icons.account_balance_wallet_outlined,
                      valueColor: AppColors.navy,
                      valueBold: true,
                      valueSize: 18,
                    ),
                  ],
                ),
              ),
              // سلال المحطات الأخرى لم تُمسّ: نطمئن العميل ونوصله إليها.
              if (otherCarts > 0) ...[
                const SizedBox(height: 14),
                Container(
                  key: const ValueKey('other-carts-note'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.water50,
                    borderRadius: AppRadius.control,
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.shopping_basket_outlined,
                          size: 18, color: AppColors.primary),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'منتجاتك من المحطات الأخرى ما زالت محفوظة في سلتك',
                          style: TextStyle(
                              fontSize: 12.5, color: AppColors.navy),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          final nav = Navigator.of(context);
                          close(0);
                          nav.push(MaterialPageRoute(
                              builder: (_) => const MyCartsScreen()));
                        },
                        child: const Text('سلتي'),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 22),
              ElevatedButton.icon(
                onPressed: () {
                  // نلتقط الـNavigator قبل إغلاق الورقة كي لا نستخدم سياقاً زال.
                  final nav = Navigator.of(context);
                  close(1);
                  nav.push(
                    MaterialPageRoute(
                      builder: (context) => OrderTrackingScreen(order: order),
                    ),
                  );
                },
                icon: const Icon(Icons.near_me_rounded),
                label: const Text('تتبّع الطلب'),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => close(0),
                child: const Text('العودة للرئيسية'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    required this.icon,
    this.valueColor,
    this.valueBold = false,
    this.valueSize = 14,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color? valueColor;
  final bool valueBold;
  final double valueSize;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 19, color: AppColors.primary),
        const SizedBox(width: 10),
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.textSecondary,
          ),
        ),
        const Spacer(),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
          value,
          textAlign: TextAlign.end,
          style: TextStyle(
            fontSize: valueSize,
            fontWeight: valueBold ? FontWeight.w700 : FontWeight.w600,
            color: valueColor ?? AppColors.textPrimary,
          ),
        ),
        ),
      ],
    );
  }
}
