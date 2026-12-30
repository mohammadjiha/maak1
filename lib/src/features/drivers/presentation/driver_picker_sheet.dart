import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../orders/domain/order.dart';
import '../../reports/application/reports_providers.dart';
import '../application/driver_providers.dart';
import '../domain/station_driver.dart';

/// نتيجة اختيار المندوب: [driver] = null يعني «بلا مندوب» (المحطة توصّل).
typedef DriverChoice = ({StationDriver? driver});

/// يختار صاحب المحطة مندوباً مفعّلاً، مع عدد طلباته الجارية لتوزيع الحمل.
/// يعيد null إن تراجع.
Future<DriverChoice?> showDriverPicker(
  BuildContext context, {
  String currentDriverId = '',
  bool allowNone = true,
}) {
  return showModalBottomSheet<DriverChoice>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _DriverPicker(
        currentDriverId: currentDriverId, allowNone: allowNone),
  );
}

class _DriverPicker extends ConsumerWidget {
  const _DriverPicker({required this.currentDriverId, required this.allowNone});

  final String currentDriverId;
  final bool allowNone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drivers = ref.watch(stationDriversProvider).value ?? const [];
    final orders = ref.watch(stationOrdersProvider).value ?? const <Order>[];
    int load(String uid) => orders
        .where((o) => o.assignedDriverId == uid && o.status.isOpen)
        .length;
    final active = [for (final d in drivers) if (d.active) d];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('إسناد لمندوب',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            const SizedBox(height: 8),
            if (active.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'لا مندوبين مفعّلين بعد. ادعُ مندوباً من «المندوبون» في حسابي.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
            for (final d in active)
              ListTile(
                leading: const Icon(Icons.delivery_dining),
                title: Text(d.name),
                subtitle: Text(load(d.uid) == 0
                    ? 'لا طلبات جارية'
                    : '${load(d.uid)} طلبات جارية'),
                trailing: d.uid == currentDriverId
                    ? const Icon(Icons.check, color: AppColors.success)
                    : null,
                onTap: () => Navigator.of(context).pop((driver: d)),
              ),
            if (allowNone && currentDriverId.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.storefront_outlined),
                title: const Text('بلا مندوب (توصيل من حساب المحطة)'),
                onTap: () => Navigator.of(context).pop((driver: null)),
              ),
          ],
        ),
      ),
    );
  }
}
