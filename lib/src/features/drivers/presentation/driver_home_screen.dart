import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_dialogs.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/ds.dart';
import '../../auth/application/auth_providers.dart';
import '../../chat/domain/chat_message.dart';
import '../../orders/application/order_providers.dart';
import '../../orders/domain/order.dart';
import '../../orders/presentation/batch_delivery_screen.dart';
import '../../orders/presentation/chat_screen.dart';
import '../../orders/presentation/driver_delivery_screen.dart';
import '../../orders/presentation/widgets/cash_confirm.dart';
import '../../stations/application/station_providers.dart';
import '../application/driver_providers.dart';

/// واجهة المندوب بحسابه المستقل: الطلبات المسندة إليه فقط، بلا مالية ولا
/// منتجات ولا إعدادات محطة (القواعد تفرض ذلك، لا الواجهة وحدها).
class DriverHomeScreen extends ConsumerWidget {
  const DriverHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final record = ref.watch(myDriverRecordProvider);
    final stationId = ref.watch(myDriverStationIdProvider);
    final station =
        stationId == null ? null : ref.watch(stationProvider(stationId)).value;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('طلبات التوصيل'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'customer') {
                await ref.read(driverCustomerModeProvider.notifier).set(true);
              } else if (v == 'leave') {
                final ok = await confirmAction(
                  context,
                  title: 'ترك العمل كمندوب؟',
                  message: 'لن ترى طلبات ${station?.name ?? 'المحطة'} بعد الآن، '
                      'ويعود حسابك حساب عميل عادياً.',
                  confirmLabel: 'ترك العمل',
                );
                if (ok) {
                  await ref.read(driverActionsProvider.notifier).leave();
                }
              } else if (v == 'logout') {
                await ref.read(authRepositoryProvider).signOut();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                  value: 'customer', child: Text('التبديل لوضع العميل')),
              PopupMenuItem(value: 'leave', child: Text('ترك العمل كمندوب')),
              PopupMenuItem(value: 'logout', child: Text('تسجيل الخروج')),
            ],
          ),
        ],
      ),
      body: record.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _Notice(
          icon: Icons.cloud_off,
          title: 'تعذّر تحميل حالة حسابك',
          body: 'تحقق من الإنترنت ثم أعد المحاولة.',
          action: () => ref.invalidate(myDriverRecordProvider),
          actionLabel: 'إعادة المحاولة',
        ),
        data: (driver) {
          if (driver == null) {
            return _Notice(
              icon: Icons.person_off_outlined,
              title: 'لم تعد مندوباً لهذه المحطة',
              body: 'أزالتك المحطة من مندوبيها. يمكنك العودة لحساب عادي.',
              action: () => ref.read(driverActionsProvider.notifier).leave(),
              actionLabel: 'العودة لحساب عادي',
            );
          }
          if (!driver.active) {
            return const _Notice(
              icon: Icons.pause_circle_outline,
              title: 'حسابك كمندوب موقوف مؤقتاً',
              body: 'أوقفت المحطة حسابك، فلا تظهر لك طلبات. تواصل مع صاحب '
                  'المحطة لإعادة تفعيله.',
            );
          }
          return _AssignedOrders(stationName: station?.name ?? '');
        },
      ),
    );
  }
}

class _AssignedOrders extends ConsumerWidget {
  const _AssignedOrders({required this.stationName});

  final String stationName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myDriverOrdersProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => _Notice(
        icon: Icons.cloud_off,
        title: 'تعذّر تحميل الطلبات',
        body: '$e',
        action: () => ref.invalidate(myDriverOrdersProvider),
        actionLabel: 'إعادة المحاولة',
      ),
      data: (orders) {
        final active = [
          for (final o in orders)
            if (o.status == OrderStatus.onTheWay ||
                o.status == OrderStatus.arrived)
              o,
        ];
        final ready = [
          for (final o in orders)
            if (o.status == OrderStatus.ready) o,
        ];
        final preparing = [
          for (final o in orders)
            if (o.status == OrderStatus.preparing) o,
        ];
        final today = DateTime.now();
        final done = [
          for (final o in orders)
            if (o.status == OrderStatus.delivered &&
                _sameDay(o.finishedAt, today))
              o,
        ];
        final tripIds = [for (final o in [...active, ...ready]) o.id];

        if (active.isEmpty && ready.isEmpty && preparing.isEmpty && done.isEmpty) {
          return const _Notice(
            icon: Icons.local_shipping_outlined,
            title: 'لا طلبات مسندة إليك الآن',
            body: 'حين تسند لك المحطة طلباً يظهر هنا ويصلك إشعار.',
          );
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (stationName.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('مندوب $stationName',
                    style: const TextStyle(color: AppColors.textSecondary)),
              ),
            if (tripIds.length >= 2)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => BatchDeliveryScreen(orderIds: tripIds))),
                  icon: const Icon(Icons.alt_route, color: Colors.white),
                  label: Text('جولة توصيل (${tripIds.length} طلبات)',
                      style: const TextStyle(color: Colors.white)),
                ),
              ),
            if (active.isNotEmpty) ...[
              const _Header('الطلب في الطريق'),
              for (final o in active) _OrderCard(order: o),
            ],
            if (ready.isNotEmpty) ...[
              const _Header('الطلبات المسندة إليك'),
              for (final o in ready) _OrderCard(order: o),
            ],
            if (preparing.isNotEmpty) ...[
              const _Header('قيد التجهيز في المحطة'),
              for (final o in preparing) _OrderCard(order: o),
            ],
            if (done.isNotEmpty) ...[
              _Header('سلّمتها اليوم (${done.length})'),
              for (final o in done) _OrderCard(order: o),
            ],
          ],
        );
      },
    );
  }

  static bool _sameDay(DateTime? a, DateTime b) =>
      a != null && a.year == b.year && a.month == b.month && a.day == b.day;
}

class _OrderCard extends ConsumerWidget {
  const _OrderCard({required this.order});

  final Order order;

  Future<void> _call(BuildContext context, String phone) async {
    if (phone.trim().isEmpty) {
      showAppSnack(context, 'لا رقم للعميل، راسله من الدردشة.');
      return;
    }
    final uri = Uri(scheme: 'tel', path: phone.trim());
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (context.mounted) {
      showAppSnack(context, 'تعذّر فتح الاتصال على هذا الجهاز.',
          type: SnackType.error);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final o = order;
    final open = o.status.isOpen;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('${o.displayNumber} · ${o.customerName}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                StatusBadge(label: o.status.label),
              ],
            ),
            const SizedBox(height: 6),
            Text(o.addressSummary, style: const TextStyle(fontSize: 13)),
            if (o.addressLandmark.isNotEmpty)
              Text('علامة مميزة: ${o.addressLandmark}',
                  style: const TextStyle(
                      fontSize: 12.5, color: AppColors.textSecondary)),
            if ((o.floorNumber ?? '').isNotEmpty)
              Text('توصيل للطابق ${o.floorNumber}',
                  style: const TextStyle(fontSize: 12.5)),
            if (o.note.isNotEmpty)
              Text('ملاحظة: ${o.note}',
                  style: const TextStyle(
                      fontSize: 12.5, color: AppColors.textSecondary)),
            const SizedBox(height: 6),
            Text(
                '${o.itemCount} قطع · ${o.total.toStringAsFixed(2)} د.أ · '
                '${o.paymentMethod.label}',
                style: const TextStyle(fontSize: 12.5)),
            CashStatus(order: o, by: 'driver'),
            if (o.deliveryIssue.isNotEmpty && o.status == OrderStatus.ready)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: StatusBadge(
                    label: 'تعذّر سابقاً: ${o.deliveryIssue}',
                    tone: BadgeTone.warning),
              ),
            if (open) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  IconButton(
                    tooltip: 'اتصال بالعميل',
                    onPressed: () => _call(context, o.addressPhone),
                    icon: const Icon(Icons.call, color: AppColors.primary),
                  ),
                  IconButton(
                    tooltip: 'مراسلة العميل',
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ChatScreen(
                          threadPath: 'orders/${o.id}/messages',
                          title: o.customerName,
                          role: ChatRole.driver,
                          phone: o.addressPhone,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.chat_bubble_outline,
                        color: AppColors.primary),
                  ),
                  const Spacer(),
                  if (o.status == OrderStatus.ready)
                    ElevatedButton(
                      onPressed: () => _start(context, ref),
                      child: const Text('ابدأ التوصيل'),
                    )
                  else if (o.status == OrderStatus.onTheWay ||
                      o.status == OrderStatus.arrived)
                    ElevatedButton(
                      onPressed: () => _open(context),
                      child: Text(o.status == OrderStatus.arrived
                          ? 'الوصول إلى العميل'
                          : 'الطلب في الطريق'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _open(BuildContext context) => Navigator.of(context).push(
      MaterialPageRoute(
          builder: (_) => DriverDeliveryScreen(order: order, asDriver: true)));

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    final ok = await ref.read(orderActionsProvider.notifier).dispatch(order.id);
    if (!context.mounted) return;
    if (!ok) {
      showAppSnack(context, 'تعذّر بدء التوصيل: ربما تغيّرت حالة الطلب.',
          type: SnackType.error);
      return;
    }
    _open(context);
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
        child: Text(text,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      );
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.title,
    required this.body,
    this.action,
    this.actionLabel,
  });

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback? action;
  final String? actionLabel;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 56, color: AppColors.textSecondary),
              const SizedBox(height: 12),
              Text(title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 17)),
              const SizedBox(height: 6),
              Text(body,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textSecondary)),
              if (action != null) ...[
                const SizedBox(height: 16),
                OutlinedButton(onPressed: action, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      );
}
