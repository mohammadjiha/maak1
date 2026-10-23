import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/ds.dart';
import '../../../orders/application/order_providers.dart';
import '../../../orders/domain/order.dart';
import '../../../orders/presentation/widgets/order_ui.dart';
import '../../application/admin_providers.dart';
import '../admin_nav.dart';
import '../widgets/admin_ui.dart';
import 'admin_chats_screen.dart';
import 'admin_dashboard_screen.dart';
import 'admin_stations_screen.dart';
import 'admin_users_screen.dart';

enum _OrderFilter { all, open, pending, delivered, cancelled }

/// كل طلبات المنصّة (آخر 300) مع بحث وتصفية.
class AdminOrdersScreen extends ConsumerStatefulWidget {
  const AdminOrdersScreen({super.key});

  @override
  ConsumerState<AdminOrdersScreen> createState() => _AdminOrdersScreenState();
}

class _AdminOrdersScreenState extends ConsumerState<AdminOrdersScreen> {
  String _q = '';
  _OrderFilter _filter = _OrderFilter.all;

  bool _match(Order o, Map<String, String> customers,
      Map<String, String> stations) {
    final ok = switch (_filter) {
      _OrderFilter.all => true,
      _OrderFilter.open => o.status.isOpen,
      _OrderFilter.pending => o.status == OrderStatus.pending,
      _OrderFilter.delivered => o.status == OrderStatus.delivered,
      _OrderFilter.cancelled => o.status == OrderStatus.cancelled,
    };
    if (!ok) return false;
    final q = _q.trim();
    if (q.isEmpty) return true;
    return o.displayNumber.contains(q.toUpperCase()) ||
        o.customerName.contains(q) ||
        o.stationName.contains(q) ||
        // الاسم المحفوظ في الطلب قديم لو غيّر العميل/المحطة الاسم لاحقاً،
        // فنبحث بالاسم الحالي أيضاً.
        (customers[o.customerId] ?? '').contains(q) ||
        (stations[o.stationId] ?? '').contains(q) ||
        o.addressPhone.contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(adminRecentOrdersProvider);
    final all = async.value ?? const <Order>[];
    final customers = <String, String>{
      for (final u in ref.watch(adminUsersByIdProvider).entries)
        u.key: u.value.str('fullName'),
    };
    final stations = <String, String>{
      for (final st in ref.watch(adminStationsProvider).value ?? const [])
        st.id: st.name,
    };
    final list =
        all.where((o) => _match(o, customers, stations)).toList();
    final repo = ref.read(adminRepositoryProvider)!;

    return AdminPage(
      title: 'الطلبات',
      subtitle: async.hasValue ? 'آخر ${all.length} طلب على المنصّة' : null,
      body: adminPagedBody<Order>(
        async: async,
        items: list,
        idOf: (o) => o.id,
        resetKey: (_q, _filter),
        onRetry: () => ref.invalidate(adminRecentOrdersProvider),
        onRefresh: () async => ref.invalidate(adminRecentOrdersProvider),
        header: [
          AdminSearchField(
            hint: 'رقم الطلب، اسم العميل، المحطة، أو الهاتف',
            value: _q,
            onChanged: (v) => setState(() => _q = v),
          ),
          const SizedBox(height: 10),
          AdminFilterChips<_OrderFilter>(
            options: [
              (_OrderFilter.all, 'الكل (${all.length})'),
              (_OrderFilter.open,
                  'جارية (${all.where((o) => o.status.isOpen).length})'),
              (_OrderFilter.pending, 'بانتظار المحطة'),
              (_OrderFilter.delivered, 'مكتملة'),
              (_OrderFilter.cancelled, 'ملغاة'),
            ],
            selected: _filter,
            onSelected: (f) => setState(() => _filter = f),
          ),
          const SizedBox(height: 10),
        ],
        empty: const AdminEmptyLine('لا طلبات مطابقة', icon: Icons.receipt_long),
        itemBuilder: (_, o) => AdminOrderTile(order: o),
        action: adminDeleteAction<Order>(
          repo,
          one: 'الطلب',
          many: 'طلبات',
          pathOf: (o) => 'orders/${o.id}',
          warning: 'يختفي من سجلات العميل والمحطة وتقاريرها وعمولاتها.',
        ),
      ),
    );
  }
}

/// تفاصيل طلب للمشرف: كل البيانات + تغيير الحالة بأي اتجاه.
class AdminOrderDetailScreen extends ConsumerWidget {
  const AdminOrderDetailScreen({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminOrderProvider(orderId));
    final o = async.value;

    if (o == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('تفاصيل الطلب')),
        body: async.isLoading
            ? const Center(child: CircularProgressIndicator())
            : const AdminEmptyLine('الطلب غير موجود'),
      );
    }

    return AdminPage(
      title: 'طلب ${o.displayNumber}',
      subtitle: adminDateTime(o.createdAt),
      actions: [
        IconButton(
          tooltip: 'نسخ رقم الطلب',
          icon: const Icon(Icons.copy_rounded, size: 20),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: o.displayNumber));
            showAppSnack(context, 'نُسخ رقم الطلب', type: SnackType.success);
          },
        ),
        IconButton(
          tooltip: 'حذف الطلب نهائياً',
          icon: const Icon(Icons.delete_outline_rounded,
              color: AppColors.danger),
          onPressed: () async {
            final nav = Navigator.of(context);
            final ok = await runAdminAction(
              context,
              () => ref.read(adminRepositoryProvider)!.delete('orders/${o.id}'),
              success: 'انحذف الطلب نهائياً',
              confirmTitle: 'حذف الطلب نهائياً؟',
              confirmMessage: 'رح ينحذف من قاعدة البيانات عند الكل، وما في '
                  'تراجع. يختفي من سجلات العميل والمحطة وتقاريرها.',
              confirmLabel: 'حذف نهائي',
              destructive: true,
              confirmIcon: Icons.delete_outline_rounded,
            );
            if (ok) nav.maybePop();
          },
        ),
      ],
      bottom: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: ElevatedButton.icon(
          onPressed: () => _changeStatus(context, ref, o),
          icon: const Icon(Icons.swap_horiz_rounded),
          label: const Text('تغيير حالة الطلب'),
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.navy),
        ),
      ),
      children: [
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(o.stationName,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                  OrderStatusBadge(status: o.status),
                ],
              ),
              if (o.isTest) ...[
                const SizedBox(height: 6),
                const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: StatusBadge(
                      label: 'طلب تجريبي', tone: BadgeTone.neutral),
                ),
              ],
              if (o.status != OrderStatus.cancelled) ...[
                const SizedBox(height: 14),
                OrderProgressBar(status: o.status),
              ],
              if (o.status == OrderStatus.cancelled) ...[
                const SizedBox(height: 10),
                Text(
                  'أُلغي (${_who(o)})${(o.cancelReason ?? '').isEmpty ? '' : ': ${o.cancelReason}'}',
                  style: const TextStyle(
                      color: AppColors.dangerInk, fontSize: 13, height: 1.5),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        AdminPanel(
          title: 'العميل',
          icon: Icons.person_rounded,
          child: Column(
            children: [
              AdminInfoRow('الاسم', o.customerName,
                  onTap: o.customerId.isEmpty
                      ? null
                      : () => pushAdmin(
                          context, AdminUserDetailScreen(uid: o.customerId))),
              AdminInfoRow('الهاتف', o.addressPhone,
                  ltr: true,
                  onTap: o.addressPhone.isEmpty
                      ? null
                      : () => adminCall(o.addressPhone)),
              AdminInfoRow('العنوان',
                  [o.addressLabel, o.addressSummary].where((e) => e.isNotEmpty).join(' — ')),
              if (o.addressLandmark.isNotEmpty)
                AdminInfoRow('علامة مميزة', o.addressLandmark),
              AdminInfoRow(
                'موقع التوصيل',
                o.latitude != null && o.longitude != null
                    ? 'فتح على الخريطة'
                    : 'بدون دبوس على الخريطة',
                onTap: o.latitude != null && o.longitude != null
                    ? () => adminOpenUrl(mapLinkFor(o.latitude!, o.longitude!))
                    : null,
              ),
              if ((o.floorNumber ?? '').isNotEmpty)
                AdminInfoRow('الطابق', o.floorNumber!),
              if (o.note.isNotEmpty) AdminInfoRow('ملاحظة', o.note),
            ],
          ),
        ),
        AdminPanel(
          title: 'المحطة والتوصيل',
          icon: Icons.water_drop_rounded,
          child: Column(
            children: [
              AdminInfoRow('المحطة', o.stationName,
                  onTap: () => pushAdmin(
                      context, AdminStationDetailScreen(stationId: o.stationId))),
              AdminInfoRow('المندوب', o.driverName ?? ''),
              AdminInfoRow('هاتف المندوب', o.driverPhone ?? '', ltr: true),
              AdminInfoRow('طريقة الدفع', o.paymentMethod.label),
            ],
          ),
        ),
        AdminPanel(
          title: 'الأصناف والحساب',
          icon: Icons.receipt_long_rounded,
          child: Column(
            children: [
              for (final it in o.items)
                AdminInfoRow('${it.name} ×${it.quantity}',
                    adminMoney(it.total, digits: 2)),
              const Divider(),
              AdminInfoRow('رسوم التوصيل',
                  o.deliveryFee == 0 ? 'مجاني' : adminMoney(o.deliveryFee, digits: 2)),
              if (o.discount > 0)
                AdminInfoRow('الخصم', '-${adminMoney(o.discount, digits: 2)}'),
              AdminInfoRow('الإجمالي', adminMoney(o.total, digits: 2),
                  valueColor: AppColors.navy),
            ],
          ),
        ),
        _OrderChatPanel(order: o),
        if (o.statusHistory.isNotEmpty)
          AdminPanel(
            title: 'سجل الحالة',
            icon: Icons.history_rounded,
            child: Column(
              children: [
                for (final e in o.statusHistory)
                  AdminInfoRow(e.status.label, adminDateTime(e.at), ltr: true),
              ],
            ),
          ),
      ],
    );
  }

  static String _who(Order o) => o.cancelledByCustomer
      ? 'العميل'
      : o.cancelledByAdmin
          ? 'الإدارة'
          : o.cancelledBySystem
              ? 'تلقائياً'
              : 'المحطة';

  Future<void> _changeStatus(
      BuildContext context, WidgetRef ref, Order o) async {
    final next = await showModalBottomSheet<OrderStatus>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: Text('اختر الحالة الجديدة',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                'يظهر التغيير فوراً عند العميل وصاحب المحطة.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
              ),
            ),
            const SizedBox(height: 8),
            for (final s in OrderStatus.values)
              ListTile(
                leading: Icon(
                  s == o.status
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: s == o.status ? AppColors.primary : AppColors.textTertiary,
                ),
                title: Text(s.label),
                enabled: s != o.status,
                onTap: () => Navigator.pop(ctx, s),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (next == null || !context.mounted) return;

    final repo = ref.read(orderRepositoryProvider);
    if (next == OrderStatus.cancelled) {
      final reason = await promptText(context,
          title: 'سبب الإلغاء (يظهر للعميل)',
          hint: 'مثال: تعذّر التواصل مع المحطة',
          confirmLabel: 'إلغاء الطلب');
      if (reason == null || !context.mounted) return;
      await runAdminAction(
        context,
        () => repo.cancel(o.id, by: 'admin', reason: reason),
        success: 'أُلغي الطلب وأُبلغ الطرفان',
      );
      return;
    }
    await runAdminAction(
      context,
      () => next == OrderStatus.delivered
          ? repo.markDelivered(o.id, by: 'admin')
          : repo.updateStatus(o.id, next),
      success: 'تغيّرت الحالة إلى «${next.label}»',
      confirmTitle: 'تغيير الحالة؟',
      confirmMessage: 'من «${o.status.label}» إلى «${next.label}».',
      confirmIcon: Icons.swap_horiz_rounded,
    );
  }
}

/// محادثة الطلب بين العميل والمحطة: آخر رسالة وفتح المحادثة كاملة.
class _OrderChatPanel extends ConsumerWidget {
  const _OrderChatPanel({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = 'orders/${order.id}/messages';
    final messages = ref.watch(adminMessagesProvider(path)).value ?? const [];
    final last = messages.lastOrNull;
    return AdminPanel(
      title: 'محادثة الطلب (${messages.length})',
      icon: Icons.chat_bubble_outline_rounded,
      child: Column(children: [
        AdminInfoRow(
          last == null
              ? 'ما في رسائل بين العميل والمحطة'
              : '${last.str('role') == 'owner' ? 'المحطة' : 'العميل'}: ${last.str('text')}',
          last == null ? '' : adminAgo(last.date('createdAt')),
        ),
        if (messages.isNotEmpty)
          AdminInfoRow('عرض المحادثة كاملة', 'فتح',
              onTap: () => pushAdmin(
                    context,
                    AdminConversationScreen(
                      path: path,
                      title: 'محادثة طلب ${order.displayNumber}',
                      customerId: order.customerId,
                      stationId: order.stationId,
                    ),
                  )),
      ]),
    );
  }
}
