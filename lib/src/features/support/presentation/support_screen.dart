import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/prefs/hidden_items.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/ds.dart';
import '../../../core/ui/paged_list.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/app_errors.dart';
import '../../account_type/domain/account_type.dart';
import '../../auth/application/auth_providers.dart';
import '../../profile/application/profile_providers.dart';
import '../../stations/application/station_providers.dart';
import '../application/ticket_providers.dart';
import '../domain/ticket.dart';
import 'support_chat_screen.dart';
import 'widgets/support_chat.dart';
import '../../../core/persistence/draft_autosaver.dart';
import '../../../core/persistence/local_store.dart';

Color priorityColor(TicketPriority p) => switch (p) {
      TicketPriority.high => Colors.red,
      TicketPriority.medium => Colors.orange,
      TicketPriority.low => Colors.blueGrey,
    };

Color statusColor(TicketStatus s) => switch (s) {
      TicketStatus.open => AppColors.primary,
      TicketStatus.inProgress => Colors.orange,
      TicketStatus.waiting => Colors.purple,
      TicketStatus.resolved => Colors.green,
    };

/// شاشة الدعم: محادثات المستخدم مع فريق الدعم (السوبر أدمن)، ولصاحب
/// المحطة تبويب ثانٍ بشكاوى العملاء على محطته.
class SupportScreen extends ConsumerStatefulWidget {
  const SupportScreen({super.key});

  @override
  ConsumerState<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends ConsumerState<SupportScreen> {
  int _tab = 0; // 0 محادثاتي مع الدعم، 1 شكاوى محطتي (لصاحب المحطة)

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentProfileProvider).value;
    final isOwner = profile?.accountType == AccountType.stationOwner;
    final tab = isOwner ? _tab : 0;
    final tickets =
        ref.watch(tab == 1 ? ownerTicketsProvider : myTicketsProvider);
    final mine = ref.watch(myTicketsProvider).value ?? const <Ticket>[];
    final complaints = ref.watch(ownerTicketsProvider).value ?? const <Ticket>[];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('المساعدة والدعم'),
        actions: [
          if (tab == 0)
            TextButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const NewTicketScreen())),
              icon: const Icon(Icons.report_gmailerrorred_rounded, size: 20),
              label: const Text('شكوى'),
            ),
        ],
      ),
      // المحادثة المباشرة مع الإدارة؛ الشكوى المفصّلة (على محطة) من الأعلى.
      floatingActionButton: tab == 0
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const SupportChatScreen())),
              icon: const Icon(Icons.chat_rounded),
              label: const Text('راسل الإدارة',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            )
          : null,
      body: tickets.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => AppErrorView(error: e),
        data: (all) {
          // التذاكر المحلولة يمكن حذفها من القائمة (تبقى محفوظة عند الدعم).
          final hidden = ref.watch(hiddenItemsProvider('tickets'));
          final list = all.where((t) => !hidden.contains(t.id)).toList();
          final hiddenCtrl = ref.read(hiddenItemsControllerProvider.notifier);
          return PagedList<Ticket>(
            resetKey: tab,
            items: list,
            idOf: (t) => t.id,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            spacing: 10,
            bottomExtra: tab == 0 ? 96 : 24,
            header: [
              if (isOwner) ...[
                SegmentedTabs(
                  labels: [
                    'مع الدعم${_count(mine.where((t) => t.customerUnread).length)}',
                    'شكاوى محطتي${_count(complaints.where((t) => t.status == TicketStatus.open).length)}',
                  ],
                  index: tab,
                  onChanged: (i) => setState(() => _tab = i),
                ),
                const SizedBox(height: 12),
              ],
              if (tab == 0) const _SupportIntro(),
            ],
            empty: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: const BoxDecoration(
                      color: AppColors.water50, shape: BoxShape.circle),
                  child: const Icon(Icons.support_agent_rounded,
                      size: 34, color: AppColors.primary),
                ),
                const SizedBox(height: 12),
                Text(
                  tab == 1
                      ? 'لا توجد شكاوى على محطتك'
                      : 'ما في محادثات مع الدعم بعد',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  tab == 1
                      ? 'لما عميل يشتكي على محطتك بتوصلك هون.'
                      : 'اضغط «راسل الإدارة» وفريقنا بيرد عليك هون.',
                  style: const TextStyle(
                      fontSize: 12.5, color: AppColors.textSecondary),
                ),
              ],
            ),
            itemBuilder: (_, t) => _TicketCard(ticket: t, asOwner: tab == 1),
            action: ListBulkAction<Ticket>(
              canSelect: (t) => t.status == TicketStatus.resolved,
              run: (items) =>
                  hiddenCtrl.hideAll('tickets', items.map((t) => t.id)),
              undo: (items) =>
                  hiddenCtrl.unhideAll('tickets', items.map((t) => t.id)),
              doneMessage: (n) =>
                  n == 1 ? 'انحذفت التذكرة من قائمتك' : 'انحذفت $n تذاكر من قائمتك',
            ),
          );
        },
      ),
    );
  }

  static String _count(int n) => n > 0 ? ' ($n)' : '';
}

/// تعريف قصير بالدعم أعلى قائمة المحادثات.
class _SupportIntro extends StatelessWidget {
  const _SupportIntro();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.navy, AppColors.primaryDark],
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Row(
        children: [
          Icon(Icons.support_agent_rounded, color: Colors.white, size: 30),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'فريق دعم غيث بيرد عليك مباشرة هون، وبيوصلك إشعار مع كل رد.',
              style: TextStyle(color: Colors.white, height: 1.5, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _TicketCard extends StatelessWidget {
  const _TicketCard({required this.ticket, this.asOwner = false});
  final Ticket ticket;

  /// بطاقة شكوى على محطة صاحب الحساب (لا محادثة مع الدعم).
  final bool asOwner;

  @override
  Widget build(BuildContext context) {
    // «رد جديد»: لصاحب التذكرة من الدعم/المحطة، ولصاحب المحطة من العميل.
    final unread = asOwner
        ? ticket.lastSenderRole == TicketRole.customer &&
            ticket.status == TicketStatus.open
        : ticket.customerUnread;
    return AppCard(
      padding: const EdgeInsets.all(14),
      borderColor: unread ? AppColors.primary.withValues(alpha: 0.5) : null,
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => TicketDetailScreen(ticketId: ticket.id))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.water50,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              asOwner ? Icons.report_gmailerrorred_rounded : Icons.forum_rounded,
              color: ticketAccent(ticket),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                    child: Text(ticket.subject,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontWeight:
                                unread ? FontWeight.w800 : FontWeight.w700,
                            fontSize: 14.5)),
                  ),
                  const SizedBox(width: 6),
                  Text(supportAgo(ticket.activityAt),
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.textTertiary)),
                ]),
                const SizedBox(height: 3),
                Text(
                  supportPreview(ticket),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12.5,
                      color: unread
                          ? AppColors.textPrimary
                          : AppColors.textSecondary),
                ),
                const SizedBox(height: 6),
                Row(children: [
                  StatusBadge(
                    label: ticket.status.label,
                    tone: switch (ticket.status) {
                      TicketStatus.resolved => BadgeTone.success,
                      TicketStatus.waiting => BadgeTone.warning,
                      _ => BadgeTone.water,
                    },
                  ),
                  const SizedBox(width: 6),
                  Text('#${ticket.number}',
                      style: const TextStyle(
                          fontSize: 11.5, color: AppColors.textTertiary)),
                  const Spacer(),
                  if (unread) const NewReplyBadge(),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// محادثة التذكرة: صاحب التذكرة يراسل الدعم مباشرة (أو صاحب المحطة يرد
/// على شكوى محطته). الرسائل لحظية من الطرفين.
class TicketDetailScreen extends ConsumerStatefulWidget {
  const TicketDetailScreen({super.key, required this.ticketId});
  final String ticketId;

  @override
  ConsumerState<TicketDetailScreen> createState() =>
      _TicketDetailScreenState();
}

class _TicketDetailScreenState extends ConsumerState<TicketDetailScreen> {
  late final TextDraftBinding _draft;

  @override
  void initState() {
    super.initState();
    // ما كُتب ولم يُرسل يبقى بعد الخروج من الشاشة أو إغلاق التطبيق.
    _draft = TextDraftBinding.attach(
      controller: _reply,
      store: ref.read(localStoreProvider),
      uid: ref.read(authRepositoryProvider).currentUserId,
      namespace: StoreNamespace.chatDraft,
      id: 'ticket:${widget.ticketId}',
    );
  }

  final _reply = TextEditingController();
  bool _sending = false;
  bool _markedRead = false;

  @override
  void dispose() {
    _draft.dispose();
    _reply.dispose();
    super.dispose();
  }

  Future<void> _send(Ticket t, {TicketStatus? status}) async {
    final text = _reply.text.trim();
    if (text.isEmpty && status == null) return;
    final uid = ref.read(authStateProvider).value;
    // صاحب المحطة يرد على شكوى محطته؛ غير ذلك صاحب التذكرة يكلّم الدعم.
    final role = uid != null && uid == t.ownerId && uid != t.customerId
        ? TicketRole.owner
        : TicketRole.customer;
    setState(() => _sending = true);
    final ok = await ref.read(ticketActionsProvider.notifier).reply(
          widget.ticketId,
          text.isEmpty ? 'غيّرت حالة الشكوى إلى «${status!.label}»' : text,
          role: role,
          newStatus: status,
        );
    if (!mounted) return;
    setState(() => _sending = false);
    if (ok) {
      _reply.clear();
    } else {
      showAppSnack(context, 'ما وصلت الرسالة، تأكد من الإنترنت وجرّب مرة ثانية.',
          type: SnackType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ticketAsync = ref.watch(ticketProvider(widget.ticketId));
    final messages =
        ref.watch(ticketMessagesProvider(widget.ticketId)).value ?? const [];
    final uid = ref.watch(authStateProvider).value;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Column(
          children: [
            Text(ticketAsync.value?.isSupportChat == true
                ? 'إدارة غيث'
                : 'الدعم الفني'),
            Text(
              ticketAsync.value?.status.label ?? '',
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
      body: ticketAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => AppErrorView(error: e),
        data: (t) {
          if (t == null) {
            return const Center(child: Text('التذكرة غير موجودة'));
          }
          final isOwnerView = uid == t.ownerId && uid != t.customerId;
          // فتح المحادثة = قراءة الردود الجديدة.
          if (!isOwnerView && t.customerUnread && !_markedRead) {
            _markedRead = true;
            ref.read(ticketActionsProvider.notifier).markRead(t.id);
          }
          if (!t.customerUnread) _markedRead = false;

          return Column(
            children: [
              Expanded(
                child: SupportChatList(
                  ticket: t,
                  messages: messages,
                  isMine: (m) => isOwnerView
                      ? m.role == TicketRole.owner
                      : m.role == TicketRole.customer,
                  header: t.isSupportChat
                      ? null
                      : TicketSummaryCard(
                          ticket: t,
                          trailing: isOwnerView
                              ? null
                              : StatusBadge(label: t.status.label),
                        ),
                ),
              ),
              if (isOwnerView) _ownerStatusRow(t),
              SupportReplyBar(
                controller: _reply,
                sending: _sending,
                onSend: () => _send(t),
                hint: isOwnerView ? 'رد على العميل…' : 'اكتب رسالتك للدعم…',
                footer: isOwnerView ? null : supportFooterFor(t),
              ),
            ],
          );
        },
      ),
    );
  }

  /// صاحب المحطة يغيّر حالة الشكوى على محطته.
  Widget _ownerStatusRow(Ticket t) => Container(
        color: AppColors.surface,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              // المحطة لا تغلق شكوى مرفوعة عليها ولا تعيد فتحها: الإغلاق
              // للعميل أو للدعم الفني (القواعد تفرض ذلك أيضاً).
              for (final s in const [
                TicketStatus.inProgress,
                TicketStatus.waiting,
              ])
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    label: Text(s.label),
                    selected: t.status == s,
                    onSelected:
                        t.status == s ? null : (_) => _send(t, status: s),
                  ),
                ),
            ],
          ),
        ),
      );
}

/// إنشاء تذكرة جديدة (للعميل).
class NewTicketScreen extends ConsumerStatefulWidget {
  const NewTicketScreen({super.key});

  @override
  ConsumerState<NewTicketScreen> createState() => _NewTicketScreenState();
}

class _NewTicketScreenState extends ConsumerState<NewTicketScreen> {
  late final TextDraftBinding _subjectDraft;
  late final TextDraftBinding _bodyDraft;

  @override
  void initState() {
    super.initState();
    // ما كُتب ولم يُرسل يبقى بعد الخروج من الشاشة أو إغلاق التطبيق.
    _subjectDraft = TextDraftBinding.attach(
      controller: _subject,
      store: ref.read(localStoreProvider),
      uid: ref.read(authRepositoryProvider).currentUserId,
      namespace: StoreNamespace.ticketDraft,
      id: 'new:subject',
    );
    _bodyDraft = TextDraftBinding.attach(
      controller: _body,
      store: ref.read(localStoreProvider),
      uid: ref.read(authRepositoryProvider).currentUserId,
      namespace: StoreNamespace.ticketDraft,
      id: 'new:body',
    );
  }

  final _subject = TextEditingController();
  final _body = TextEditingController();
  String _department = kTicketDepartments.first;
  TicketPriority _priority = TicketPriority.medium;
  String? _stationId;

  /// مشاركة الشكوى مع المحطة المختارة لترد عليها. افتراضياً لا: الشكوى
  /// تذهب لفريق الدعم وحده، فلا تنكشف للمحطة دون قصد.
  bool _shareWithStation = false;

  @override
  void dispose() {
    _subjectDraft.dispose();
    _bodyDraft.dispose();
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stations = ref.watch(visibleStationsProvider);
    final busy = ref.watch(createTicketProvider).isLoading;
    // صاحب المحطة يراسل دعم المنصّة نفسه، فلا يختار محطة.
    final isOwner = ref.watch(currentProfileProvider).value?.accountType ==
        AccountType.stationOwner;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('راسل الدعم')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _label('موضوع الشكوى'),
          TextField(
            controller: _subject,
            inputFormatters: [LengthLimitingTextInputFormatter(200)],
            decoration: _dec('عنوان مختصر للمشكلة'),
          ),
          const SizedBox(height: 14),
          _label('القسم'),
          DropdownButtonFormField<String>(
            initialValue: _department,
            decoration: _dec(''),
            items: [
              for (final d in kTicketDepartments)
                DropdownMenuItem(value: d, child: Text(d)),
            ],
            onChanged: (v) => setState(() => _department = v!),
          ),
          if (!isOwner) ...[
            const SizedBox(height: 14),
            _label('المحطة (اختياري)'),
            DropdownButtonFormField<String>(
              initialValue: _stationId,
              decoration: _dec('اختر المحطة المعنيّة'),
              items: [
                const DropdownMenuItem(value: null, child: Text('دعم عام')),
                for (final s in stations)
                  DropdownMenuItem(value: s.id, child: Text(s.name)),
              ],
              onChanged: (v) => setState(() => _stationId = v),
            ),
            if (_stationId != null) ...[
              const SizedBox(height: 6),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _shareWithStation,
                onChanged: (v) =>
                    setState(() => _shareWithStation = v ?? false),
                title: const Text('اسمح للمحطة بقراءة الشكوى والرد عليها',
                    style: TextStyle(fontSize: 13.5)),
                subtitle: Text(
                  _shareWithStation
                      ? 'ستظهر الشكوى وردودها للمحطة ولفريق الدعم.'
                      : 'الشكوى تصل لفريق الدعم وحده، ولا تراها المحطة.',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ],
          const SizedBox(height: 14),
          _label('الأولوية'),
          Wrap(
            spacing: 8,
            children: [
              for (final p in TicketPriority.values)
                ChoiceChip(
                  label: Text(p.label),
                  selected: _priority == p,
                  onSelected: (_) => setState(() => _priority = p),
                ),
            ],
          ),
          const SizedBox(height: 14),
          _label('تفاصيل الشكوى'),
          TextField(
            controller: _body,
            inputFormatters: [LengthLimitingTextInputFormatter(4000)],
            maxLines: 5,
            decoration: _dec('اشرح المشكلة بالتفصيل…'),
          ),
          const SizedBox(height: 22),
          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: busy ? null : _submit,
              child: busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Text('إرسال التذكرة'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    if (_subject.text.trim().isEmpty || _body.text.trim().isEmpty) {
      showAppSnack(context, 'أدخل الموضوع والتفاصيل.', type: SnackType.error);
      return;
    }
    final stations = ref.read(visibleStationsProvider);
    final matches = stations.where((s) => s.id == _stationId).toList();
    final station = matches.isEmpty ? null : matches.first;
    final ok = await ref.read(createTicketProvider.notifier).submit(
          subject: _subject.text.trim(),
          department: _department,
          body: _body.text.trim(),
          priority: _priority,
          stationId: station?.id ?? '',
          stationName: station?.name ?? '',
          // لا تصل المحطة إلا بموافقة العميل الصريحة.
          ownerId: _shareWithStation ? (station?.ownerId ?? '') : '',
        );
    if (ok) {
      // أُرسلت: لا مسودة تعود عند فتح «راسل الدعم» لاحقاً.
      await _subjectDraft.clear();
      await _bodyDraft.clear();
    }
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      showAppSnack(context, 'وصلت رسالتك لفريق الدعم، وبيوصلك إشعار لما يردّوا.',
          type: SnackType.success);
    } else {
      showAppSnack(context, 'تعذّر الإرسال، حاول ثانية.', type: SnackType.error);
    }
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
      );

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: AppColors.surface,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.border)),
      );
}
