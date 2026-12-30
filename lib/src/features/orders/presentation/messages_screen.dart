import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/prefs/hidden_items.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/ds.dart';
import '../../../core/ui/paged_list.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_errors.dart';
import '../../../core/ui/skeletons.dart';
import '../../auth/application/auth_providers.dart';
import '../../chat/application/chat_providers.dart';
import '../../chat/domain/chat_message.dart';
import '../../stations/application/station_providers.dart';
import '../../support/presentation/widgets/support_thread_tile.dart';
import '../application/order_providers.dart';
import '../domain/order.dart';
import 'chat_screen.dart';

/// محادثة واحدة في القائمة: مع محطة (عامة) أو مع مندوب طلب جارٍ.
class _Thread {
  const _Thread({
    required this.path,
    required this.hideKey,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.last,
    this.order,
    this.phone,
  });

  final String path;

  /// مفتاح الإخفاء المحلي عند السحب (معرّف المحطة أو مسار محادثة الطلب).
  final String hideKey;
  final String title;
  final String subtitle;
  final IconData icon;
  final ChatMessage? last;
  final Order? order;
  final String? phone;
}

/// قائمة محادثات العميل: كل محادثة فيها رسائل فعلاً — مع المحطات (حتى لو
/// بدأها قبل أن يطلب) ومع مندوب أي طلب جارٍ — الأحدث أولاً.
class MessagesScreen extends ConsumerWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(authStateProvider).value;
    final ordersAsync = ref.watch(myOrdersProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('الرسائل')),
      body: ordersAsync.when(
        loading: () => const SkeletonList(),
        error: (error, _) => AppErrorView(
          error: error,
          onRetry: () => ref.invalidate(myOrdersProvider),
        ),
        data: (orders) {
          if (uid == null) return const _Empty();
          final threads = _collect(ref, uid, orders);
          final hiddenCtrl = ref.read(hiddenItemsControllerProvider.notifier);
          return PagedList<_Thread>(
            items: threads,
            empty: const _Empty(),
            idOf: (t) => t.path,
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            spacing: 10,
            // محادثة الإدارة مثبّتة دائماً أعلى القائمة.
            header: const [SupportThreadTile(), SizedBox(height: 10)],
            itemBuilder: (_, t) => _ThreadTile(thread: t),
            action: ListBulkAction<_Thread>(
              run: (items) => hiddenCtrl.hideAll(
                  'messages', items.map((t) => t.hideKey)),
              undo: (items) => hiddenCtrl.unhideAll(
                  'messages', items.map((t) => t.hideKey)),
              doneMessage: (n) =>
                  n == 1 ? 'انحذفت المحادثة' : 'انحذفت $n محادثات',
            ),
          );
        },
      ),
    );
  }

  List<_Thread> _collect(WidgetRef ref, String uid, List<Order> orders) {
    final hidden = ref.watch(hiddenItemsProvider('messages'));
    final blocked = ref.watch(hiddenItemsProvider('blocked_threads'));
    final opened = ref.watch(hiddenItemsProvider('opened_station_chats'));
    final allStations = ref.watch(stationsProvider).value ?? const [];

    final phones = <String, String>{
      for (final s in allStations) s.id: s.phone,
    };

    final threads = <_Thread>[];

    // ١) محادثات مندوب التوصيل للطلبات الجارية.
    for (final o in orders) {
      if (!o.status.isOpen) continue;
      final path = orderThreadPath(o.id);
      if (hidden.contains(path) || blocked.contains(path)) continue;
      final last = ref.watch(lastMessageProvider(path)).value;
      final driverActive = o.status == OrderStatus.onTheWay ||
          o.status == OrderStatus.arrived;
      if (last == null && !driverActive) continue;
      threads.add(_Thread(
        path: path,
        hideKey: path,
        title: customerOrderChatTitle(o),
        subtitle: 'طلب ${o.displayNumber}',
        icon: Icons.delivery_dining,
        last: last,
        order: o,
        // المندوب المسند: رقمه هو. وإلا رقم المحطة الحالي إن غيّرته بعد
        // الطلب، وإلا المحفوظ في الطلب.
        phone: o.isAssigned && (o.driverPhone ?? '').trim().isNotEmpty
            ? o.driverPhone
            : (phones[o.stationId] ?? '').trim().isNotEmpty
            ? phones[o.stationId]
            : o.driverPhone,
      ));
    }

    // ٢) محادثات المحطات: من طلب منها أو فتح محادثتها — التي فيها رسائل فقط.
    // الاسم الحالي للمحطة يغلب الاسم المحفوظ في الطلب (لو غيّرت اسمها)؛
    // اسم الطلب احتياط فقط لمحطة حُذفت.
    final names = <String, String>{
      for (final o in orders)
        if (o.stationId.isNotEmpty) o.stationId: o.stationName,
      for (final s in allStations) s.id: s.name,
    };
    final stationIds = <String>{
      for (final o in orders)
        if (o.stationId.isNotEmpty) o.stationId,
      ...opened,
    };
    for (final id in stationIds) {
      final path = stationThreadPath(id, uid);
      if (hidden.contains(id) || blocked.contains(path)) continue;
      final last = ref.watch(lastMessageProvider(path)).value;
      if (last == null) continue; // لا نعرض محادثات فارغة.
      threads.add(_Thread(
        path: path,
        hideKey: id,
        title: 'محطة ${names[id] ?? ''}'.trim(),
        subtitle: '',
        icon: Icons.storefront,
        last: last,
        phone: phones[id],
      ));
    }

    // الأحدث أولاً؛ محادثة مندوب نشطة بلا رسائل تبقى في الأعلى.
    threads.sort((a, b) {
      final at = a.last?.createdAt;
      final bt = b.last?.createdAt;
      if (at == null && bt == null) return 0;
      if (at == null) return -1;
      if (bt == null) return 1;
      return bt.compareTo(at);
    });
    return threads;
  }
}

class _ThreadTile extends StatelessWidget {
  const _ThreadTile({required this.thread});

  final _Thread thread;

  String _time(DateTime? t) {
    if (t == null) return '';
    final l = t.toLocal();
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final sameDay =
        l.year == now.year && l.month == now.month && l.day == now.day;
    return sameDay ? '${two(l.hour)}:${two(l.minute)}' : '${l.day}/${l.month}';
  }

  @override
  Widget build(BuildContext context) {
    final preview = thread.last?.text ??
        (thread.order != null
            ? 'المندوب في الطريق — راسله من هنا'
            : '');

    return AppCard(
      padding: const EdgeInsets.all(12),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            threadPath: thread.path,
            title: thread.title,
            role: ChatRole.customer,
            phone: thread.phone,
            trackingOrder: thread.order,
          ),
        ),
      ),
      child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                gradient: thread.order != null ? AppGradients.avatar : null,
                color: thread.order != null ? null : AppColors.water50,
                shape: BoxShape.circle,
              ),
              child: Icon(thread.icon,
                  color: thread.order != null
                      ? Colors.white
                      : AppColors.primary,
                  size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(thread.title,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                                color: AppColors.textPrimary),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                      ),
                      Text(_time(thread.last?.createdAt),
                          style: const TextStyle(
                              fontSize: 11.5, color: AppColors.textSecondary)),
                    ],
                  ),
                  if (thread.subtitle.isNotEmpty)
                    Text(thread.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.primaryDark)),
                  const SizedBox(height: 3),
                  Text(preview,
                      style: const TextStyle(
                          fontSize: 13, color: AppColors.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.chat_bubble_outline,
      title: 'لا توجد محادثات بعد',
      message:
          'ابدأ محادثة من صفحة أي محطة بزر «راسل المحطة»، وأثناء التوصيل '
          'تظهر هنا محادثة المندوب.',
    );
  }
}
