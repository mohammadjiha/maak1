import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/ds.dart';
import '../../domain/order.dart';

/// لون شارة كل حالة — دلالي: انتظار برتقالي، تقدّم أزرق، تمّ أخضر، إلغاء أحمر.
BadgeTone orderStatusTone(OrderStatus status) => switch (status) {
      OrderStatus.pending => BadgeTone.warning,
      OrderStatus.preparing || OrderStatus.ready => BadgeTone.water,
      OrderStatus.onTheWay || OrderStatus.arrived => BadgeTone.deep,
      OrderStatus.delivered => BadgeTone.success,
      OrderStatus.cancelled => BadgeTone.danger,
    };

/// شارة حالة الطلب.
class OrderStatusBadge extends StatelessWidget {
  const OrderStatusBadge({super.key, required this.status});

  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    return StatusBadge(
      label: status.label,
      tone: orderStatusTone(status),
      dot: status.isOpen,
    );
  }
}

/// شريط تقدّم مقسّم لخمس مراحل + سطر «الخطوة X من 5».
class OrderProgressBar extends StatelessWidget {
  const OrderProgressBar({
    super.key,
    required this.status,
    this.showCaption = true,
  });

  final OrderStatus status;
  final bool showCaption;

  @override
  Widget build(BuildContext context) {
    if (status == OrderStatus.cancelled) return const SizedBox.shrink();
    final current = status.stepIndex;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var i = 0; i < kOrderStepLabels.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  height: 6,
                  decoration: BoxDecoration(
                    color: i <= current
                        ? (status == OrderStatus.delivered
                            ? AppColors.success
                            : AppColors.primary)
                        : AppColors.water100,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (showCaption) ...[
          const SizedBox(height: 7),
          Row(
            children: [
              Text(
                status == OrderStatus.arrived
                    ? 'وصل المندوب'
                    : kOrderStepLabels[current],
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                'الخطوة ${current + 1} من ${kOrderStepLabels.length}',
                style: const TextStyle(
                    fontSize: 11.5, color: AppColors.textSecondary),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// تاريخ مختصر مقروء: «اليوم 3:40 م» / «أمس» / «12/9».
String shortOrderDate(DateTime? at) {
  if (at == null) return '';
  final now = DateTime.now();
  final local = at.toLocal();
  final h = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final m = local.minute.toString().padLeft(2, '0');
  final time = '$h:$m ${local.hour < 12 ? 'ص' : 'م'}';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(local.year, local.month, local.day);
  // تقريب لأن يوم تغيير التوقيت الصيفي ٢٣ أو ٢٥ ساعة.
  final diff = (today.difference(day).inHours / 24).round();
  if (diff == 0) return 'اليوم $time';
  if (diff == 1) return 'أمس $time';
  return '${local.day}/${local.month}${local.year != now.year ? '/${local.year}' : ''}';
}
