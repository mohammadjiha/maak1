import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_dialogs.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/ds.dart';
import '../../orders/domain/order.dart';
import '../../reports/application/reports_providers.dart';
import '../application/driver_providers.dart';
import '../domain/station_driver.dart';
import 'driver_picker_sheet.dart';

/// صاحب المحطة يدير مندوبيه: دعوة برمز لمرة واحدة، إيقاف/تفعيل، حذف، وإسناد
/// الطلبات غير المسندة حسب المنطقة. كل مندوب بحسابه المستقل، فلا يُشارك
/// حساب المحطة مع أحد.
class StationDriversScreen extends ConsumerWidget {
  const StationDriversScreen({super.key});

  Future<void> _invite(BuildContext context, WidgetRef ref) async {
    final code = await ref.read(driverActionsProvider.notifier).createInvite();
    if (!context.mounted) return;
    if (code == null) {
      showAppSnack(context, 'تعذّر إنشاء الدعوة، حاول مجدداً',
          type: SnackType.error);
      return;
    }
    await _showCode(context, code);
  }

  Future<void> _showCode(BuildContext context, String code) =>
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('رمز دعوة المندوب'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectableText(code,
                  style: const TextStyle(
                      fontSize: 28,
                      letterSpacing: 4,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              const Text(
                'أرسله للمندوب. يسجّل حساباً في غيث، ثم من «حسابي» يختار '
                '«الانضمام كمندوب توصيل» ويكتب الرمز. الرمز لمرة واحدة '
                'وينتهي بعد 7 أيام.',
                style: TextStyle(fontSize: 13, height: 1.5),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code));
                Navigator.of(ctx).pop();
                showAppSnack(context, 'نُسخ الرمز');
              },
              child: const Text('نسخ'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('تم'),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drivers = ref.watch(stationDriversProvider);
    final invites = ref.watch(stationInvitesProvider).value ?? const [];
    final orders = ref.watch(stationOrdersProvider).value ?? const <Order>[];
    final busy = ref.watch(driverActionsProvider).isLoading;

    // طلبات مقبولة لم تُسند بعد، مجمّعة حسب المنطقة.
    final unassigned = [
      for (final o in orders)
        if (!o.isAssigned &&
            (o.status == OrderStatus.preparing ||
                o.status == OrderStatus.ready))
          o,
    ];
    final byArea = <String, List<Order>>{};
    for (final o in unassigned) {
      (byArea[orderArea(o)] ??= []).add(o);
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('المندوبون')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: busy ? null : () => _invite(context, ref),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('دعوة مندوب'),
      ),
      body: drivers.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('تعذّر التحميل: $e')),
        data: (list) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            if (byArea.isNotEmpty) ...[
              const _Title('طلبات بانتظار الإسناد'),
              for (final e in byArea.entries)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.place_outlined),
                    title: Text(e.key),
                    subtitle: Text('${e.value.length} طلبات: '
                        '${e.value.map((o) => o.displayNumber).join('، ')}'),
                    trailing: TextButton(
                      onPressed: busy
                          ? null
                          : () => _assignArea(context, ref, e.value),
                      child: const Text('إسناد'),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
            ],
            const _Title('مندوبو المحطة'),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'لا مندوبين بعد. اضغط «دعوة مندوب» وأرسل الرمز له. لكل '
                  'مندوب حسابه، ولا يرى إلا الطلبات التي تسندها إليه.',
                  style: TextStyle(color: AppColors.textSecondary, height: 1.5),
                ),
              ),
            for (final d in list)
              _DriverTile(
                driver: d,
                openOrders: orders
                    .where((o) => o.assignedDriverId == d.uid && o.status.isOpen)
                    .toList(),
              ),
            if (invites.isNotEmpty) ...[
              const SizedBox(height: 12),
              const _Title('دعوات لم تُستعمل'),
              for (final i in invites)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.vpn_key_outlined),
                    title: Text(i.code,
                        style: const TextStyle(letterSpacing: 2)),
                    subtitle: Text(i.isExpired() ? 'منتهية' : 'سارية'),
                    onTap: () => _showCode(context, i.code),
                    trailing: IconButton(
                      tooltip: 'حذف الدعوة',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => ref
                          .read(driverActionsProvider.notifier)
                          .deleteInvite(i.code),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _assignArea(
      BuildContext context, WidgetRef ref, List<Order> orders) async {
    final choice = await showDriverPicker(context, allowNone: false);
    final driver = choice?.driver;
    if (driver == null || !context.mounted) return;
    final done =
        await ref.read(driverActionsProvider.notifier).assignMany(orders, driver);
    if (!context.mounted) return;
    showAppSnack(
      context,
      done == orders.length
          ? 'أُسندت ${orders.length} طلبات إلى ${driver.name}'
          : 'أُسند $done من ${orders.length}؛ تغيّرت حالة البقية',
      type: done == orders.length ? SnackType.success : SnackType.error,
    );
  }
}

class _DriverTile extends ConsumerWidget {
  const _DriverTile({required this.driver, required this.openOrders});

  final StationDriver driver;
  final List<Order> openOrders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onTheWay =
        openOrders.where((o) => o.status == OrderStatus.onTheWay).length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.delivery_dining, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(driver.name,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      if (driver.phone.isNotEmpty)
                        Text(driver.phone,
                            style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textSecondary)),
                    ],
                  ),
                ),
                Switch(
                  value: driver.active,
                  onChanged: (v) async {
                    if (!v && onTheWay > 0) {
                      final ok = await confirmAction(
                        context,
                        title: 'إيقاف مندوب في الطريق؟',
                        message: 'معه $onTheWay طلبات في الطريق. سيفقد وصوله '
                            'إليها فوراً، فأعد إسنادها لمندوب آخر.',
                        confirmLabel: 'إيقاف',
                      );
                      if (!ok) return;
                    }
                    await ref
                        .read(driverActionsProvider.notifier)
                        .setActive(driver, v);
                  },
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                StatusBadge(
                  label: driver.active ? 'مفعّل' : 'موقوف',
                  tone: driver.active ? BadgeTone.success : BadgeTone.neutral,
                ),
                StatusBadge(
                    label: openOrders.isEmpty
                        ? 'لا طلبات جارية'
                        : '${openOrders.length} طلبات جارية'),
                if (onTheWay > 0)
                  StatusBadge(
                      label: '$onTheWay في الطريق', tone: BadgeTone.warning),
              ],
            ),
            if (openOrders.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  openOrders
                      .map((o) => '${o.displayNumber} (${o.status.label})')
                      .join('، '),
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: () async {
                  final ok = await confirmAction(
                    context,
                    title: 'حذف ${driver.name} من المندوبين؟',
                    message: 'يفقد وصوله لطلبات المحطة فوراً. الطلبات المسندة '
                        'إليه تبقى بلا مندوب حتى تعيد إسنادها.',
                    confirmLabel: 'حذف',
                  );
                  if (ok) {
                    await ref.read(driverActionsProvider.notifier).remove(driver);
                  }
                },
                child: const Text('حذف',
                    style: TextStyle(color: AppColors.danger)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: Text(text,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      );
}
