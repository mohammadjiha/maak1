import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_errors.dart';
import '../../../core/ui/ds.dart';
import '../../../core/ui/skeletons.dart';
import '../../chat/application/chat_providers.dart';
import '../../chat/domain/chat_message.dart';
import '../../reports/application/reports_providers.dart';
import 'chat_screen.dart';

/// رسائل العملاء العامة للمحطة (من زر «راسل المحطة» في صفحتها)، الأحدث
/// أولاً. محادثات الطلبات تبقى داخل تفاصيل كل طلب.
class OwnerChatsScreen extends ConsumerWidget {
  const OwnerChatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chatsAsync = ref.watch(ownerStationChatsProvider);
    final stationId = ref.watch(ownerStationIdProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('رسائل العملاء')),
      body: chatsAsync.when(
        loading: () => const SkeletonList(),
        error: (e, _) => AppErrorView(
          error: e,
          title: 'تعذّر تحميل الرسائل',
          onRetry: () => ref.invalidate(ownerStationChatsProvider),
        ),
        data: (chats) {
          if (chats.isEmpty || stationId == null) {
            return const EmptyState(
              icon: Icons.chat_bubble_outline_rounded,
              title: 'لا رسائل من العملاء بعد',
              message: 'لما يراسلك عميل من صفحة محطتك بتظهر محادثته هنا.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
            itemCount: chats.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, i) => _ChatTile(
              chat: chats[i],
              stationId: stationId,
            ),
          );
        },
      ),
    );
  }
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({required this.chat, required this.stationId});

  final StationChat chat;
  final String stationId;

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
    final name = chat.customerName.trim().isEmpty ? 'عميل' : chat.customerName;
    final waiting = chat.awaitingReply;

    return AppCard(
      padding: const EdgeInsets.all(12),
      borderColor: waiting ? AppColors.water200 : null,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            threadPath: stationThreadPath(stationId, chat.customerId),
            title: name,
            role: ChatRole.owner,
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppGradients.avatar,
            ),
            alignment: Alignment.center,
            child: Text(
              name.characters.first,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 17),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              color: AppColors.textPrimary)),
                    ),
                    Text(_time(chat.lastAt),
                        style: const TextStyle(
                            fontSize: 11, color: AppColors.textSecondary)),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  waiting ? chat.lastText : 'أنت: ${chat.lastText}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: waiting
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                    fontWeight: waiting ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
