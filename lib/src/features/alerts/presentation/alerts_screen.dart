import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/prefs/hidden_items.dart';
import '../../../core/theme/app_colors.dart';
import '../../announcements/announcements.dart';
import '../application/alerts_providers.dart';
import '../domain/app_alert.dart';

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
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('التنبيهات',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          if (orderAlerts.isNotEmpty)
            TextButton(
              onPressed: () => ref.read(alertsProvider.notifier).clear(),
              child: const Text('مسح تنبيهات الطلبات'),
            ),
        ],
      ),
      body: alerts.isEmpty
          ? const _Empty()
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: alerts.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final alert = alerts[i];
                return Dismissible(
                  key: ValueKey(alert.id),
                  direction: DismissDirection.endToStart,
                  onDismissed: (_) => _deleteAlert(alert),
                  background: _DismissBg(),
                  child: _AlertTile(alert: alert),
                );
              },
            ),
    );
  }

  /// حذف تنبيه واحد: إعلان المشرف يُخفى محلياً، وتنبيه الطلب يُحذف فعلياً.
  void _deleteAlert(AppAlert alert) {
    if (alert.id.startsWith('ann_')) {
      final annId = alert.id.substring(4);
      ref.read(hiddenItemsProvider('announcements').notifier).hide(annId);
    } else {
      ref.read(alertsProvider.notifier).remove(alert.id);
    }
  }
}

/// خلفية حمراء تظهر أثناء السحب للحذف.
class _DismissBg extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: AlignmentDirectional.centerStart,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.red.shade400,
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Icon(Icons.delete_outline, color: Colors.white),
    );
  }
}

class _AlertTile extends StatelessWidget {
  const _AlertTile({required this.alert});
  final AppAlert alert;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = _visual(alert.kind);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: alert.read ? Colors.grey.shade200 : color.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (!alert.read)
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.only(left: 6),
                        decoration: BoxDecoration(
                            color: color, shape: BoxShape.circle),
                      ),
                    Expanded(
                      child: Text(alert.title,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: AppColors.navy)),
                    ),
                    Text(_relative(alert.createdAt),
                        style: const TextStyle(
                            color: Colors.grey, fontSize: 10)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(alert.body,
                    style: const TextStyle(color: Colors.grey, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  (IconData, Color) _visual(AlertKind kind) => switch (kind) {
        AlertKind.newOrder => (Icons.receipt_long, AppColors.primary),
        AlertKind.onTheWay => (Icons.local_shipping_outlined, Colors.blue),
        AlertKind.arrived => (Icons.pin_drop_outlined, Colors.indigo),
        AlertKind.delivered => (Icons.check_circle_outline, Colors.green),
        AlertKind.cancelled => (Icons.cancel_outlined, Colors.red),
        AlertKind.announcement => (Icons.campaign, AppColors.primary),
        AlertKind.general => (Icons.notifications_none, Colors.grey),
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
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.notifications_none, size: 56, color: Colors.grey),
          SizedBox(height: 12),
          Text('لا توجد تنبيهات',
              style: TextStyle(fontWeight: FontWeight.w700)),
          SizedBox(height: 6),
          Text('ستظهر هنا إشعارات طلباتك',
              style: TextStyle(fontSize: 12, color: Colors.grey)),
        ],
      ),
    );
  }
}
