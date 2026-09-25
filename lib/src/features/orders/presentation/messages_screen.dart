import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/prefs/hidden_items.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/application/auth_providers.dart';
import '../../chat/application/chat_providers.dart';
import '../../chat/domain/chat_message.dart';
import '../application/order_providers.dart';
import 'chat_screen.dart';

/// قائمة محادثات العميل مع المحطات (محادثة عامة لكل محطة، لا ترتبط بطلب).
class MessagesScreen extends ConsumerWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(authStateProvider).value;
    final ordersAsync = ref.watch(myOrdersProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('الرسائل'),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: ordersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('حدث خطأ: $error')),
        data: (orders) {
          if (uid == null) return const _Empty();
          final hidden = ref.watch(hiddenItemsProvider('messages'));
          final blocked = ref.watch(hiddenItemsProvider('blocked_threads'));
          // محطات فريدة تعامل معها العميل (باستثناء المخفيّة والمحظورة).
          final seen = <String>{};
          final stations = <({String id, String name})>[];
          for (final o in orders) {
            if (o.stationId.isNotEmpty &&
                !hidden.contains(o.stationId) &&
                !blocked.contains(stationThreadPath(o.stationId, uid)) &&
                seen.add(o.stationId)) {
              stations.add((id: o.stationId, name: o.stationName));
            }
          }
          if (stations.isEmpty) return const _Empty();

          return ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: stations.length,
            separatorBuilder: (_, __) =>
                Divider(height: 1, color: Colors.grey.shade200, indent: 80),
            itemBuilder: (_, i) => Dismissible(
              key: ValueKey(stations[i].id),
              direction: DismissDirection.endToStart,
              onDismissed: (_) => ref
                  .read(hiddenItemsProvider('messages').notifier)
                  .hide(stations[i].id),
              background: Container(
                alignment: AlignmentDirectional.centerStart,
                padding: const EdgeInsets.symmetric(horizontal: 24),
                color: Colors.red.shade400,
                child: const Icon(Icons.delete_outline, color: Colors.white),
              ),
              child: _StationTile(
                stationId: stations[i].id,
                stationName: stations[i].name,
                customerId: uid,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _StationTile extends ConsumerWidget {
  const _StationTile({
    required this.stationId,
    required this.stationName,
    required this.customerId,
  });

  final String stationId;
  final String stationName;
  final String customerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = stationThreadPath(stationId, customerId);
    final last = ref.watch(lastMessageProvider(path)).value;
    final preview = last?.text ?? 'ابدأ المحادثة مع المحطة';
    final time = last?.createdAt == null
        ? ''
        : '${last!.createdAt!.hour.toString().padLeft(2, '0')}:${last.createdAt!.minute.toString().padLeft(2, '0')}';

    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            threadPath: path,
            title: 'محطة $stationName',
            role: ChatRole.customer,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: AppColors.primary.withValues(alpha: 0.1),
              child: const Icon(Icons.water_drop,
                  color: AppColors.primary, size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('محطة $stationName',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: AppColors.textPrimary),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                      ),
                      Text(time,
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.textSecondary)),
                    ],
                  ),
                  const SizedBox(height: 4),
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
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.chat_bubble_outline,
              size: 56, color: AppColors.dotInactive),
          const SizedBox(height: 14),
          const Text('لا توجد محادثات بعد',
              style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text('محادثاتك مع المحطات ستظهر هنا',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
        ],
      ),
    );
  }
}
