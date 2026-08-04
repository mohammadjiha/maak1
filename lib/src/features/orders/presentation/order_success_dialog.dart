import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../home/presentation/customer_shell.dart';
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
    // تنسيق رقم الطلب ليصبح مثلاً MW-20481 (استخدام جزء من الـ ID الحقيقي)
    final shortId = order.id.length > 5
        ? order.id.substring(order.id.length - 5).toUpperCase()
        : order.id.toUpperCase();
    final displayId = '#MW-$shortId';

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).padding.bottom, // Safe area bottom
      ),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // الهيدر (Ma'ak & Close)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    "Ma'ak",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primaryDark,
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      ref.read(customerTabIndexProvider.notifier).state = 1; // My orders tab
                      Navigator.of(context).popUntil((route) => route.isFirst);
                    },
                    icon: const Icon(Icons.close, color: AppColors.textPrimary),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              
              // الأيقونة الدائرية
              Container(
                width: context.scale(120),
                height: context.scale(120),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primary.withValues(alpha: 0.1),
                ),
                child: Center(
                  child: Container(
                    width: context.scale(80),
                    height: context.scale(80),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.primaryDark,
                        width: 4,
                      ),
                    ),
                    child: const Icon(
                      Icons.check,
                      color: AppColors.primaryDark,
                      size: 40,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              
              // نصوص النجاح
              Text(
                'تم إرسال طلبك بنجاح',
                style: TextStyle(
                  fontSize: context.scale(22),
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'ستقوم محطة ${order.stationName} بمراجعة طلبك الآن.',
                style: TextStyle(
                  fontSize: context.scale(14),
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              
              // كرت التفاصيل
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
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
                    const _DetailRow(
                      label: 'وقت الوصول المتوقع',
                      value: '45-60 دقيقة',
                      icon: Icons.access_time,
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Divider(height: 1),
                    ),
                    _DetailRow(
                      label: 'طريقة الدفع',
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
                      valueColor: AppColors.primaryDark,
                      valueBold: true,
                      valueSize: 18,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              
              // زخرفة النقاط
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _Dot(color: AppColors.primary.withValues(alpha: 0.5)),
                  const SizedBox(width: 4),
                  const _Dot(color: AppColors.primaryDark),
                  const SizedBox(width: 4),
                  _Dot(color: AppColors.primary.withValues(alpha: 0.5)),
                ],
              ),
              const SizedBox(height: 24),
              
              // الأزرار
              ElevatedButton.icon(
                onPressed: () {
                  ref.read(customerTabIndexProvider.notifier).state = 1; // Tab 1: Orders
                  Navigator.of(context).popUntil((route) => route.isFirst);
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => OrderTrackingScreen(order: order),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  minimumSize: const Size.fromHeight(56),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.local_shipping_outlined, color: Colors.white),
                label: const Text(
                  'تتبع الطلب',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () {
                  ref.read(customerTabIndexProvider.notifier).state = 0; // Tab 0: Home
                  Navigator.of(context).popUntil((route) => route.isFirst);
                },
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  side: const BorderSide(color: AppColors.primary),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.home_outlined, color: AppColors.primaryDark),
                label: const Text(
                  'العودة للرئيسية',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryDark,
                  ),
                ),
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
        Icon(icon, size: 20, color: AppColors.primary),
        const SizedBox(width: 8),
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.textSecondary,
          ),
        ),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            fontSize: valueSize,
            fontWeight: valueBold ? FontWeight.w800 : FontWeight.w600,
            color: valueColor ?? AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
      ),
    );
  }
}
