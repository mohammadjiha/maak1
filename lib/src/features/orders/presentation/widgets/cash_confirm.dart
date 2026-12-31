import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/app_dialogs.dart';
import '../../../../core/ui/app_errors.dart';
import '../../../../core/ui/app_snack.dart';
import '../../application/order_providers.dart';
import '../../domain/order.dart';

String _money(double v) => '${v.toStringAsFixed(2)} د.أ';

/// سؤال المندوب أو المحطة عند تسليم طلب نقدي: هل استلمت المبلغ؟
/// true = سُلّم واستُلم المبلغ، false = سُلّم بلا نقد، null = تراجع.
Future<bool?> askCashReceived(BuildContext context, Order order) =>
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد التسليم'),
        content: Text('سلّمت الطلب ${order.displayNumber}. هل استلمت '
            '${_money(order.total)} نقداً؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('تراجع'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('سلّمته ولم أستلم'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('نعم، استلمت المبلغ'),
          ),
        ],
      ),
    );

/// حالة نقد الطلب بعد تسليمه، وزر تأكيده إن لم يؤكّده أحد. [by]: station أو
/// driver. لا يظهر لطلب غير نقدي أو لم يُسلَّم.
class CashStatus extends ConsumerWidget {
  const CashStatus({super.key, required this.order, required this.by});

  final Order order;
  final String by;

  Future<void> _confirm(BuildContext context, WidgetRef ref) async {
    final sure = await confirmAction(
      context,
      title: 'تأكيد استلام النقد؟',
      message: 'تؤكّد أنك استلمت ${_money(order.total)} نقداً ثمن هذا الطلب. '
          'لا يمكن تغيير التأكيد بعد تسجيله.',
      confirmLabel: 'نعم، استلمت المبلغ',
      destructive: false,
      icon: Icons.payments_outlined,
    );
    if (!sure || !context.mounted) return;
    final ok = await ref
        .read(orderActionsProvider.notifier)
        .confirmCash(order.id, by: by);
    if (!context.mounted) return;
    showAppSnack(
      context,
      ok
          ? 'سُجّل استلام النقد'
          : 'تعذّر التسجيل. ${friendlyError(ref.read(orderActionsProvider).error)}',
      type: ok ? SnackType.success : SnackType.error,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (order.status != OrderStatus.delivered ||
        order.paymentMethod != PaymentMethod.cash) {
      return const SizedBox.shrink();
    }
    final label = switch (order.cashConfirmedBy) {
      'driver' => 'النقد: استلمه المندوب',
      'station' => 'النقد: استلمته المحطة',
      _ => 'النقد: لم يُؤكَّد استلامه',
    };
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: order.cashPending
                    ? AppColors.warningInk
                    : AppColors.successInk,
              ),
            ),
          ),
          if (order.cashPending)
            TextButton(
              onPressed: ref.watch(orderActionsProvider).isLoading
                  ? null
                  : () => _confirm(context, ref),
              child: const Text('تأكيد الاستلام'),
            ),
        ],
      ),
    );
  }
}
