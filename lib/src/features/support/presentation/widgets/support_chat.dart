import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../domain/ticket.dart';

/// محادثة تذكرة الدعم — نفس الشكل عند صاحب التذكرة وعند السوبر أدمن:
/// أول فقاعة هي نص الشكوى، ثم الردود بالترتيب، والأحدث في الأسفل.
class SupportChatList extends StatelessWidget {
  const SupportChatList({
    super.key,
    required this.ticket,
    required this.messages,
    required this.isMine,
    this.header,
  });

  final Ticket ticket;
  final List<TicketMessage> messages;

  /// هل الرسالة من المستخدم الحالي؟ (تظهر في جهته بلون التطبيق).
  final bool Function(TicketMessage m) isMine;

  /// بطاقة تفاصيل أعلى المحادثة (تتحرك مع التمرير).
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final opening = TicketMessage(
      senderId: ticket.customerId,
      senderName: ticket.customerName,
      body: ticket.body,
      role: TicketRole.customer,
      createdAt: ticket.createdAt,
    );
    final all = [opening, ...messages];

    // reverse: تفتح المحادثة على آخر رسالة وتلحق بالجديد تلقائياً.
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      itemCount: all.length + (header == null ? 0 : 1),
      itemBuilder: (context, i) {
        if (header != null && i == all.length) {
          return Padding(
              padding: const EdgeInsets.only(bottom: 14), child: header);
        }
        final m = all[all.length - 1 - i];
        final prev = all.length - 2 - i >= 0 ? all[all.length - 2 - i] : null;
        final newDay = prev == null || !_sameDay(prev.createdAt, m.createdAt);
        return Column(
          children: [
            if (newDay) _DayChip(date: m.createdAt),
            SupportBubble(
              message: m,
              mine: isMine(m),
              senderLabel: _label(m),
              // في المحادثة المباشرة أول رسالة رسالة عادية، لا «شكوى».
              isOpening: identical(m, opening) && !ticket.isSupportChat,
            ),
          ],
        );
      },
    );
  }

  String _label(TicketMessage m) => switch (m.role) {
        TicketRole.support => kSupportSenderName,
        TicketRole.owner =>
          ticket.stationName.isEmpty ? 'المحطة' : 'محطة ${ticket.stationName}',
        TicketRole.customer =>
          m.senderName.isEmpty ? ticket.customerName : m.senderName,
      };

  static bool _sameDay(DateTime? a, DateTime? b) {
    if (a == null || b == null) return true;
    final x = a.toLocal(), y = b.toLocal();
    return x.year == y.year && x.month == y.month && x.day == y.day;
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({required this.date});
  final DateTime? date;

  @override
  Widget build(BuildContext context) {
    final d = (date ?? DateTime.now()).toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    final label = diff == 0
        ? 'اليوم'
        : diff == 1
            ? 'أمس'
            : '${d.year}/${d.month}/${d.day}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.water50,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(label,
            style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary)),
      ),
    );
  }
}

/// فقاعة رسالة: رسائلي بلون التطبيق في جهتي، والطرف الآخر أبيض باسمه.
class SupportBubble extends StatelessWidget {
  const SupportBubble({
    super.key,
    required this.message,
    required this.mine,
    required this.senderLabel,
    this.isOpening = false,
  });

  final TicketMessage message;
  final bool mine;
  final String senderLabel;

  /// نص الشكوى الأصلي (أول رسالة).
  final bool isOpening;

  @override
  Widget build(BuildContext context) {
    final fromSupport = message.role == TicketRole.support;
    final bg = mine ? AppColors.primary : AppColors.surface;
    final fg = mine ? Colors.white : AppColors.textPrimary;
    final time = message.createdAt;

    return Align(
      alignment:
          mine ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.78 > 520
                ? 520
                : MediaQuery.sizeOf(context).width * 0.78),
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 7),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadiusDirectional.only(
              topStart: const Radius.circular(16),
              topEnd: const Radius.circular(16),
              bottomStart: Radius.circular(mine ? 4 : 16),
              bottomEnd: Radius.circular(mine ? 16 : 4),
            ),
            boxShadow: mine ? null : AppShadows.sm,
            border: !mine && fromSupport
                ? Border.all(color: AppColors.water200)
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!mine || isOpening)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (fromSupport && !mine) ...[
                        const Icon(Icons.support_agent_rounded,
                            size: 14, color: AppColors.primary),
                        const SizedBox(width: 4),
                      ],
                      Flexible(
                        child: Text(
                          isOpening
                              ? 'الشكوى · $senderLabel'
                              : senderLabel,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: mine
                                ? Colors.white70
                                : (fromSupport
                                    ? AppColors.primary
                                    : AppColors.primaryDark),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Text(message.body,
                  style: TextStyle(color: fg, fontSize: 14.5, height: 1.5)),
              const SizedBox(height: 2),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Text(
                  time == null ? 'جارٍ الإرسال…' : _hhmm(time),
                  style: TextStyle(
                      fontSize: 10.5,
                      color: mine ? Colors.white70 : AppColors.textTertiary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _hhmm(DateTime t) {
    final l = t.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(l.hour)}:${two(l.minute)}';
  }
}

/// شريط كتابة الرد أسفل المحادثة.
class SupportReplyBar extends StatelessWidget {
  const SupportReplyBar({
    super.key,
    required this.controller,
    required this.sending,
    required this.onSend,
    this.hint = 'اكتب رسالتك…',
    this.footer,
  });

  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;
  final String hint;

  /// سطر صغير تحت الحقل (مثل «تم حل التذكرة — ردّك يعيد فتحها»).
  final String? footer;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      elevation: 0,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (footer != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6, right: 6, left: 6),
                child: Text(footer!,
                    style: const TextStyle(
                        fontSize: 11.5, color: AppColors.textSecondary)),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    inputFormatters: [LengthLimitingTextInputFormatter(4000)],
                    minLines: 1,
                    maxLines: 5,
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(
                      hintText: hint,
                      filled: true,
                      fillColor: AppColors.background,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: const BorderSide(color: AppColors.primary),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 48,
                  height: 48,
                  child: IconButton.filled(
                    tooltip: 'إرسال',
                    onPressed: sending ? null : onSend,
                    style: IconButton.styleFrom(
                        backgroundColor: AppColors.primary),
                    icon: sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        // send يُعكس تلقائياً في RTL.
                        : const Icon(Icons.send_rounded),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// شارة «رد جديد» للقوائم.
class NewReplyBadge extends StatelessWidget {
  const NewReplyBadge({super.key, this.label = 'رد جديد'});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.danger,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          style: const TextStyle(
              color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }
}

/// رسالة الحالة تحت حقل الرد.
String? supportFooterFor(Ticket t) => switch (t.status) {
      TicketStatus.resolved => 'التذكرة محلولة — إذا رديت رح ترجع تنفتح.',
      TicketStatus.waiting => 'الدعم ردّ عليك وبانتظار ردّك.',
      _ => null,
    };

/// وصف مختصر لآخر نشاط في قائمة التذاكر.
String supportPreview(Ticket t) {
  final who = switch (t.lastSenderRole) {
    TicketRole.support => '$kSupportSenderName: ',
    TicketRole.owner => 'المحطة: ',
    TicketRole.customer => '',
  };
  return '$who${t.lastMessage}'.replaceAll('\n', ' ');
}

/// لون أولوية التذكرة (نفسه في كل الشاشات).
Color ticketAccent(Ticket t) => t.priority == TicketPriority.high
    ? AppColors.danger
    : AppColors.primary;

/// تنسيق «منذ…» مختصر.
String supportAgo(DateTime? d) {
  if (d == null) return '';
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'الآن';
  if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} د';
  if (diff.inHours < 24) return 'منذ ${diff.inHours} س';
  if (diff.inDays < 7) return 'منذ ${diff.inDays} يوم';
  final l = d.toLocal();
  return '${l.year}/${l.month}/${l.day}';
}

/// بطاقة صغيرة بموضوع التذكرة وحالتها أعلى المحادثة.
class TicketSummaryCard extends StatelessWidget {
  const TicketSummaryCard({super.key, required this.ticket, this.trailing});
  final Ticket ticket;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.card,
        boxShadow: AppShadows.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Text('#${ticket.number}',
                style: const TextStyle(
                    fontWeight: FontWeight.w800, color: AppColors.primary)),
            const Spacer(),
            ?trailing,
          ]),
          const SizedBox(height: 6),
          Text(ticket.subject,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
          const SizedBox(height: 3),
          Text(
            [
              ticket.department,
              if (ticket.stationName.isNotEmpty) ticket.stationName,
            ].join(' · '),
            style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
