import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/prefs/hidden_items.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/ds.dart';
import '../../../core/ui/paged_list.dart';
import '../../../core/ui/skeletons.dart';
import '../../announcements/announcements.dart';
import '../application/alerts_providers.dart';
import '../domain/app_alert.dart';
import 'notification_router.dart';

class AlertsScreen extends ConsumerStatefulWidget {
  const AlertsScreen({super.key});

  @override
  ConsumerState<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends ConsumerState<AlertsScreen> {
  @override
  void initState() {
    super.initState();
    // عند فتح المركز نعتبر التنبيهات مقروءة.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(alertsProvider.notifier).markAllRead();
    });
  }

  @override
  Widget build(BuildContext context) {
    // تنبيهات الطلبات (لحظية) + إعلانات المشرف/المحطة (دائمة) في قائمة واحدة.
    final orderAlerts = ref.watch(alertsProvider);
    final announcements = ref.watch(announcementsProvider).value ?? const [];
    // إعلانات المشرف لا يملك المستخدم حذفها من Firebase، فنخفيها محلياً.
    final hiddenAnn = ref.watch(hiddenItemsProvider('announcements'));
    final alerts = <AppAlert>[
      ...orderAlerts,
      for (final a in announcements)
        if (!hiddenAnn.contains(a.id))
          AppAlert(
            id: 'ann_${a.id}',
            kind: AlertKind.announcement,
            title: a.title,
            body: a.body,
            createdAt: a.createdAt ?? DateTime.now(),
          ),
    ]..sort((x, y) => y.createdAt.compareTo(x.createdAt));

    return Scaffold(
      appBar: AppBar(
        title: const Text('التنبيهات'),
        actions: [
          if (orderAlerts.isNotEmpty)
            TextButton(
              onPressed: () => ref.read(alertsProvider.notifier).clear(),
              child: const Text('مسح الكل'),
            ),
          const SizedBox(width: 6),
        ],
      ),
      body: PagedList<AppAlert>(
        items: alerts,
        idOf: (a) => a.id,
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        spacing: 10,
        empty: const _Empty(),
        itemBuilder: (_, alert) => _AlertTile(
          alert: alert,
          // تنبيه الطلب يفتح الطلب نفسه، وتنبيه الدعم محادثته.
          onTap: alert.payload == null
              ? null
              : () => openNotificationPayload(ref, alert.payload!,
                  () => mounted ? Navigator.of(context) : null),
        ),
        action: ListBulkAction<AppAlert>(
          run: _deleteAlerts,
          undo: _restoreAlerts,
          doneMessage: (n) => n == 1 ? 'انحذف التنبيه' : 'انحذفت $n تنبيهات',
        ),
      ),
    );
  }

  /// حذف تنبيهات: إعلانات المشرف تُخفى محلياً، وتنبيهات الطلبات تُحذف فعلياً.
  Future<void> _deleteAlerts(List<AppAlert> items) async {
    final ann = [
      for (final a in items)
        if (a.id.startsWith('ann_')) a.id.substring(4),
    ];
    final own = [
      for (final a in items)
        if (!a.id.startsWith('ann_')) a.id,
    ];
    if (ann.isNotEmpty) {
      await ref
          .read(hiddenItemsControllerProvider.notifier)
          .hideAll('announcements', ann);
    }
    if (own.isNotEmpty) await ref.read(alertsProvider.notifier).removeAll(own);
  }

  Future<void> _restoreAlerts(List<AppAlert> items) async {
    final ann = [
      for (final a in items)
        if (a.id.startsWith('ann_')) a.id.substring(4),
    ];
    final own = [
      for (final a in items)
        if (!a.id.startsWith('ann_')) a,
    ];
    if (ann.isNotEmpty) {
      await ref
          .read(hiddenItemsControllerProvider.notifier)
          .unhideAll('announcements', ann);
    }
    if (own.isNotEmpty) await ref.read(alertsProvider.notifier).restore(own);
  }
}

class _AlertTile extends StatelessWidget {
  const _AlertTile({required this.alert, this.onTap});
  final AppAlert alert;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = _visual(alert.kind);
    return AppCard(
      padding: const EdgeInsets.all(14),
      // غير المقروء بخلفية سماوية خفيفة بدل الحدود الملوّنة.
      color: alert.read ? AppColors.surface : AppColors.water50,
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(alert.title,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: AppColors.textPrimary)),
                    ),
                    const SizedBox(width: 8),
                    Text(_relative(alert.createdAt),
                        style: const TextStyle(
                            color: AppColors.textSecondary, fontSize: 11.5)),
                    if (!alert.read) ...[
                      const SizedBox(width: 6),
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                            color: AppColors.primary, shape: BoxShape.circle),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(alert.body,
                    style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                        height: 1.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  (IconData, Color) _visual(AlertKind kind) => switch (kind) {
        AlertKind.newOrder => (Icons.receipt_long, AppColors.primary),
        AlertKind.accepted => (Icons.thumb_up_alt_outlined, AppColors.primary),
        AlertKind.onTheWay => (Icons.local_shipping_outlined, AppColors.navy),
        AlertKind.arrived => (Icons.pin_drop_outlined, AppColors.navy),
        AlertKind.delivered => (Icons.check_circle_outline_rounded, AppColors.success),
        AlertKind.cancelled => (Icons.cancel_outlined, AppColors.danger),
        AlertKind.edited => (Icons.edit_note_rounded, AppColors.warning),
        AlertKind.announcement => (Icons.campaign_outlined, AppColors.warning),
        AlertKind.support => (Icons.support_agent_rounded, AppColors.primary),
        AlertKind.general => (Icons.notifications_none_rounded, AppColors.textSecondary),
      };

  String _relative(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'الآن';
    if (d.inMinutes < 60) return 'منذ ${d.inMinutes} د';
    if (d.inHours < 24) return 'منذ ${d.inHours} س';
    return 'منذ ${d.inDays} ي';
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.notifications_none_rounded,
      title: 'لا توجد تنبيهات',
      message: 'هنا يوصلك كل جديد عن طلباتك والعروض.',
    );
  }
}
