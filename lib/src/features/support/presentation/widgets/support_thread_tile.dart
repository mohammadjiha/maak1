import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/ui/ds.dart';
import '../../application/ticket_providers.dart';
import '../support_chat_screen.dart';
import 'support_chat.dart';

/// بطاقة «إدارة غيث» المثبّتة أعلى قائمة الرسائل: تفتح المحادثة المباشرة مع
/// السوبر أدمن، وتعرض آخر رسالة وشارة «رد جديد».
class SupportThreadTile extends ConsumerWidget {
  const SupportThreadTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chat = ref.watch(supportChatTicketProvider);
    final unread = chat?.customerUnread ?? false;
    final preview = chat == null
        ? 'عندك سؤال أو مشكلة؟ راسلنا مباشرة'
        : supportPreview(chat);

    return AppCard(
      padding: const EdgeInsets.all(12),
      borderColor: unread ? AppColors.primary.withValues(alpha: 0.5) : null,
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const SupportChatScreen())),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: const BoxDecoration(
              gradient: AppGradients.avatar,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.support_agent_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'إدارة غيث · الدعم الفني',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: AppColors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (chat != null)
                      Text(
                        supportAgo(chat.activityAt),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        preview,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: unread
                              ? FontWeight.w700
                              : FontWeight.w400,
                          color: unread
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (unread) ...[
                      const SizedBox(width: 6),
                      const NewReplyBadge(),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
