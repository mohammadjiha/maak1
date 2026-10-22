import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/ds.dart';
import '../../../support/application/ticket_providers.dart';
import '../../../support/domain/ticket.dart';
import '../../../support/presentation/widgets/support_chat.dart';
import '../../application/admin_providers.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_doc.dart';
import '../admin_nav.dart';
import '../widgets/admin_ui.dart';
import 'admin_users_screen.dart';

const _statuses = {
  'open': ('مفتوحة', BadgeTone.warning),
  'inProgress': ('قيد المعالجة', BadgeTone.water),
  'waiting': ('بانتظار رد العميل', BadgeTone.neutral),
  'resolved': ('تم حلها', BadgeTone.success),
};
const _priorities = {
  'high': ('مرتفعة', BadgeTone.danger),
  'medium': ('متوسطة', BadgeTone.warning),
  'low': ('منخفضة', BadgeTone.neutral),
};

String tkStatus(AdminDoc t) =>
    t.str('status').isEmpty ? 'open' : t.str('status');
String tkPriority(AdminDoc t) =>
    t.str('priority').isEmpty ? 'medium' : t.str('priority');

/// التذكرة بانتظار رد الدعم: رسالة جديدة من صاحبها لم تُقرأ ولم تُحل.
bool tkNeedsSupport(AdminDoc t) {
  final ticket = Ticket.fromMap(t.id, t.data);
  return ticket.supportUnread && ticket.status != TicketStatus.resolved;
}

StatusBadge _badge(Map<String, (String, BadgeTone)> m, String k) {
  final v = m[k] ?? (k, BadgeTone.neutral);
  return StatusBadge(label: v.$1, tone: v.$2);
}

/// تذاكر الدعم: كل رسائل العملاء وأصحاب المحطات للسوبر أدمن، ما ينتظر ردّك
/// أولاً.
class AdminSupportScreen extends ConsumerStatefulWidget {
  const AdminSupportScreen({super.key});

  @override
  ConsumerState<AdminSupportScreen> createState() => _AdminSupportScreenState();
}

class _AdminSupportScreenState extends ConsumerState<AdminSupportScreen> {
  String _filter = 'needs';

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(adminCollectionProvider('tickets'));
    final tickets = (async.value ?? const <AdminDoc>[])
        .map((d) => (doc: d, t: Ticket.fromMap(d.id, d.data)))
        .toList()
      // ما ينتظر ردّك أولاً، ثم الأحدث نشاطاً.
      ..sort((a, b) {
        final na = tkNeedsSupport(a.doc), nb = tkNeedsSupport(b.doc);
        if (na != nb) return na ? -1 : 1;
        return (b.t.activityAt ?? DateTime(0))
            .compareTo(a.t.activityAt ?? DateTime(0));
      });
    int count(String s) => tickets.where((x) => tkStatus(x.doc) == s).length;
    final needs = tickets.where((x) => tkNeedsSupport(x.doc)).length;
    final list = tickets
        .where((x) {
          final s = tkStatus(x.doc);
          return switch (_filter) {
            'needs' => tkNeedsSupport(x.doc),
            'active' => s != 'resolved',
            'all' => true,
            _ => s == _filter,
          };
        })
        .map((x) => x.doc)
        .toList();
    final repo = ref.read(adminRepositoryProvider)!;

    return AdminPage(
      title: 'تذاكر الدعم',
      subtitle: needs == 0 ? 'لا رسائل بانتظار ردّك' : '$needs بانتظار ردّك',
      body: adminPagedBody<AdminDoc>(
        async: async,
        items: list,
        idOf: (t) => t.id,
        resetKey: _filter,
        onRetry: () => ref.invalidate(adminCollectionProvider('tickets')),
        onRefresh: () async =>
            ref.invalidate(adminCollectionProvider('tickets')),
        header: [
          AdminKpiGrid(children: [
            AdminKpi(
                icon: Icons.mark_chat_unread_rounded,
                value: '$needs',
                label: 'بانتظار ردّك',
                color: AppColors.danger),
            AdminKpi(
                icon: Icons.mark_email_unread_rounded,
                value: '${count('open')}',
                label: 'مفتوحة',
                color: AppColors.warning),
            AdminKpi(
                icon: Icons.hourglass_bottom_rounded,
                value: '${count('waiting')}',
                label: 'بانتظار العميل',
                color: const Color(0xFF7B57E0)),
            AdminKpi(
                icon: Icons.task_alt_rounded,
                value: '${count('resolved')}',
                label: 'تم حلها',
                color: AppColors.success),
          ]),
          const SizedBox(height: 12),
          AdminFilterChips<String>(
            options: [
              ('needs', 'بانتظار ردّك ($needs)'),
              ('active', 'النشطة'),
              ('open', 'مفتوحة'),
              ('inProgress', 'قيد المعالجة'),
              ('waiting', 'بانتظار العميل'),
              ('resolved', 'محلولة'),
              ('all', 'الكل'),
            ],
            selected: _filter,
            onSelected: (f) => setState(() => _filter = f),
          ),
          const SizedBox(height: 10),
        ],
        empty: AdminEmptyLine(
            _filter == 'needs' ? 'ما في رسائل بانتظار ردّك 🎉' : 'لا تذاكر هنا',
            icon: Icons.support_agent),
        itemBuilder: (context, d) {
          final t = Ticket.fromMap(d.id, d.data);
          final needsReply = tkNeedsSupport(d);
          return AdminListTile(
            leading: IconSquare(
              t.fromStationOwner
                  ? Icons.storefront_rounded
                  : Icons.support_agent_rounded,
              color: needsReply
                  ? AppColors.danger
                  : (t.priority == TicketPriority.high
                      ? AppColors.warning
                      : AppColors.primary),
            ),
            title: t.subject.isEmpty ? 'تذكرة #${t.number}' : t.subject,
            subtitle: [
              '${t.customerName}${t.fromStationOwner ? ' (صاحب محطة)' : ''}',
              supportPreview(t),
              supportAgo(t.activityAt),
            ].where((e) => e.isNotEmpty).join(' · '),
            trailing: needsReply
                ? const NewReplyBadge(label: 'بانتظار ردّك')
                : _badge(_statuses, tkStatus(d)),
            onTap: () =>
                pushAdmin(context, AdminTicketDetailScreen(ticketId: d.id)),
          );
        },
        action: adminDeleteAction<AdminDoc>(
          repo,
          one: 'التذكرة',
          many: 'تذاكر',
          pathOf: (t) => 'tickets/${t.id}',
          warning: 'تختفي عند العميل والمحطة كمان.',
        ),
      ),
    );
  }
}

/// محادثة مباشرة مع صاحب التذكرة + بياناته + الحالة والأولوية.
class AdminTicketDetailScreen extends ConsumerStatefulWidget {
  const AdminTicketDetailScreen({super.key, required this.ticketId});
  final String ticketId;

  @override
  ConsumerState<AdminTicketDetailScreen> createState() =>
      _AdminTicketDetailScreenState();
}

class _AdminTicketDetailScreenState
    extends ConsumerState<AdminTicketDetailScreen> {
  final _reply = TextEditingController();
  bool _sending = false;
  bool _markedRead = false;

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _reply.text.trim();
    if (body.isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref.read(adminRepositoryProvider)!.replyTicket(widget.ticketId, body);
      _reply.clear();
    } catch (_) {
      if (mounted) {
        showAppSnack(context, 'ما وصل الرد، جرّب مرة ثانية.',
            type: SnackType.error);
      }
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(ticketProvider(widget.ticketId)).value;
    final messages =
        ref.watch(ticketMessagesProvider(widget.ticketId)).value ?? const [];
    if (t == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('التذكرة')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final repo = ref.read(adminRepositoryProvider)!;

    // فتح المحادثة = قراءة رسائل العميل الجديدة.
    if (t.supportUnread && !_markedRead) {
      _markedRead = true;
      repo.markTicketRead(t.id);
    }
    if (!t.supportUnread) _markedRead = false;

    Future<void> set(Map<String, dynamic> data, String msg) => runAdminAction(
          context,
          () => repo.merge('tickets/${t.id}',
              {...data, 'updatedAt': AdminRepository.serverTime}),
          success: msg,
        );

    return Scaffold(
      appBar: AppBar(
        title: Column(
          children: [
            Text(t.customerName),
            Text(
              '${t.fromStationOwner ? 'صاحب محطة' : 'عميل'} · #${t.number}',
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          if (t.customerPhone.isNotEmpty)
            IconButton(
              tooltip: 'اتصال',
              icon: const Icon(Icons.call_rounded),
              onPressed: () => adminCall(t.customerPhone),
            ),
          IconButton(
            tooltip: 'ملف صاحب التذكرة',
            icon: const Icon(Icons.person_search_rounded),
            onPressed: t.customerId.isEmpty
                ? null
                : () => pushAdmin(
                    context, AdminUserDetailScreen(uid: t.customerId)),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            children: [
              // الحالة والأولوية بسطر قابل للتمرير فوق المحادثة.
              Container(
                color: AppColors.surface,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Column(children: [
                  AdminFilterChips<String>(
                    options: [
                      for (final e in _statuses.entries) (e.key, e.value.$1),
                    ],
                    selected: t.status.name,
                    onSelected: (s) => set({'status': s}, 'تغيّرت حالة التذكرة'),
                  ),
                  const SizedBox(height: 6),
                  AdminFilterChips<String>(
                    options: [
                      for (final e in _priorities.entries)
                        (e.key, 'أولوية ${e.value.$1}'),
                    ],
                    selected: t.priority.name,
                    onSelected: (p) => set({'priority': p}, 'تغيّرت الأولوية'),
                  ),
                ]),
              ),
              Expanded(
                child: SupportChatList(
                  ticket: t,
                  messages: messages,
                  isMine: (m) => m.role == TicketRole.support,
                  header: TicketSummaryCard(
                    ticket: t,
                    trailing: t.stationName.isEmpty
                        ? const StatusBadge(label: 'دعم عام')
                        : StatusBadge(
                            label: 'شكوى على ${t.stationName}',
                            tone: BadgeTone.warning),
                  ),
                ),
              ),
              SupportReplyBar(
                controller: _reply,
                sending: _sending,
                onSend: _send,
                hint: 'اكتب ردك على ${t.customerName}…',
                footer: t.status == TicketStatus.resolved
                    ? 'التذكرة محلولة — ردّك يوصل للعميل عادي.'
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
