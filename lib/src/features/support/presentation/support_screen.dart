import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../../account_type/domain/account_type.dart';
import '../../auth/application/auth_providers.dart';
import '../../profile/application/profile_providers.dart';
import '../../stations/application/station_providers.dart';
import '../application/ticket_providers.dart';
import '../domain/ticket.dart';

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

/// شاشة الشكاوى والدعم — تتكيّف حسب دور المستخدم (عميل/صاحب محطة).
class SupportScreen extends ConsumerWidget {
  const SupportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider).value;
    final isOwner = profile?.accountType == AccountType.stationOwner;
    final tickets = ref.watch(isOwner ? ownerTicketsProvider : myTicketsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('الشكاوى والدعم'),
        centerTitle: true,
      ),
      floatingActionButton: isOwner
          ? null
          : FloatingActionButton.extended(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const NewTicketScreen())),
              icon: const Icon(Icons.add),
              label: const Text('تذكرة جديدة'),
            ),
      body: tickets.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('تعذّر التحميل: $e')),
        data: (list) {
          if (list.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.support_agent,
                      size: 64, color: Colors.grey),
                  const SizedBox(height: 12),
                  Text(isOwner
                      ? 'لا توجد شكاوى على محطتك بعد'
                      : 'لا توجد تذاكر — أنشئ تذكرة جديدة'),
                ],
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) => _TicketCard(ticket: list[i]),
          );
        },
      ),
    );
  }
}

class _TicketCard extends StatelessWidget {
  const _TicketCard({required this.ticket});
  final Ticket ticket;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => TicketDetailScreen(ticketId: ticket.id))),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('#${ticket.number}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary)),
                const Spacer(),
                _chip(ticket.status.label, statusColor(ticket.status)),
                const SizedBox(width: 6),
                _chip(ticket.priority.label, priorityColor(ticket.priority)),
              ],
            ),
            const SizedBox(height: 8),
            Text(ticket.subject,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              '${ticket.department}${ticket.stationName.isNotEmpty ? ' · ${ticket.stationName}' : ''}',
              style: const TextStyle(
                  color: AppColors.textSecondary, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String t, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
            color: c.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20)),
        child: Text(t,
            style: TextStyle(
                color: c, fontSize: 11, fontWeight: FontWeight.w700)),
      );
}

/// تفاصيل التذكرة + سلسلة الردود + مربّع الرد (وأزرار الحالة لصاحب المحطة).
class TicketDetailScreen extends ConsumerStatefulWidget {
  const TicketDetailScreen({super.key, required this.ticketId});
  final String ticketId;

  @override
  ConsumerState<TicketDetailScreen> createState() =>
      _TicketDetailScreenState();
}

class _TicketDetailScreenState extends ConsumerState<TicketDetailScreen> {
  final _reply = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _send({TicketStatus? status}) async {
    final text = _reply.text.trim();
    if (text.isEmpty && status == null) return;
    setState(() => _sending = true);
    final ok = await ref.read(ticketActionsProvider.notifier).reply(
          widget.ticketId,
          text.isEmpty ? '(تحديث الحالة)' : text,
          newStatus: status,
        );
    if (mounted) {
      setState(() => _sending = false);
      if (ok) _reply.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ticketAsync = ref.watch(ticketProvider(widget.ticketId));
    final messages = ref.watch(ticketMessagesProvider(widget.ticketId));
    final profile = ref.watch(currentProfileProvider).value;
    final isOwner = profile?.accountType == AccountType.stationOwner;
    final uid = ref.watch(authStateProvider).value;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('تفاصيل التذكرة'), centerTitle: true),
      body: ticketAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (t) {
          if (t == null) return const Center(child: Text('التذكرة غير موجودة'));
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _header(t),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('تفاصيل الشكوى',
                              style:
                                  TextStyle(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          Text(t.body,
                              style: const TextStyle(height: 1.6)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('سجل المحادثة',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    messages.when(
                      loading: () => const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                      error: (e, _) => Text('$e'),
                      data: (msgs) => msgs.isEmpty
                          ? const Text('لا ردود بعد.',
                              style:
                                  TextStyle(color: AppColors.textSecondary))
                          : Column(
                              children: [
                                for (final m in msgs)
                                  _bubble(m, m.senderId == uid),
                              ],
                            ),
                    ),
                    if (isOwner) ...[
                      const SizedBox(height: 16),
                      _statusRow(t),
                    ],
                  ],
                ),
              ),
              _replyBar(),
            ],
          );
        },
      ),
    );
  }

  Widget _header(Ticket t) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('#${t.number}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary)),
                const Spacer(),
                _tag(t.status.label, statusColor(t.status)),
                const SizedBox(width: 6),
                _tag(t.priority.label, priorityColor(t.priority)),
              ],
            ),
            const SizedBox(height: 8),
            Text(t.subject,
                style: const TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 4),
            Text('${t.department}${t.stationName.isNotEmpty ? ' · ${t.stationName}' : ''}',
                style: const TextStyle(
                    color: AppColors.textSecondary, fontSize: 12)),
          ],
        ),
      );

  Widget _statusRow(Ticket t) => Wrap(
        spacing: 8,
        children: [
          for (final s in TicketStatus.values)
            ChoiceChip(
              label: Text(s.label),
              selected: t.status == s,
              onSelected: (_) => _send(status: s),
            ),
        ],
      );

  Widget _bubble(TicketMessage m, bool mine) => Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          constraints: const BoxConstraints(maxWidth: 280),
          decoration: BoxDecoration(
            color: mine ? AppColors.primary : AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(m.senderName,
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: mine ? Colors.white70 : AppColors.textSecondary)),
              const SizedBox(height: 3),
              Text(m.body,
                  style: TextStyle(
                      color: mine ? Colors.white : AppColors.textPrimary)),
            ],
          ),
        ),
      );

  Widget _replyBar() => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _reply,
                  decoration: InputDecoration(
                    hintText: 'اكتب ردك…',
                    filled: true,
                    fillColor: AppColors.surface,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _sending ? null : () => _send(),
                icon: const Icon(Icons.send),
              ),
            ],
          ),
        ),
      );

  Widget _tag(String t, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
            color: c.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20)),
        child: Text(t,
            style: TextStyle(
                color: c, fontSize: 11, fontWeight: FontWeight.w700)),
      );
}

/// إنشاء تذكرة جديدة (للعميل).
class NewTicketScreen extends ConsumerStatefulWidget {
  const NewTicketScreen({super.key});

  @override
  ConsumerState<NewTicketScreen> createState() => _NewTicketScreenState();
}

class _NewTicketScreenState extends ConsumerState<NewTicketScreen> {
  final _subject = TextEditingController();
  final _body = TextEditingController();
  String _department = kTicketDepartments.first;
  TicketPriority _priority = TicketPriority.medium;
  String? _stationId;

  @override
  void dispose() {
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stations = ref.watch(visibleStationsProvider);
    final busy = ref.watch(createTicketProvider).isLoading;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('تذكرة جديدة'), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _label('موضوع الشكوى'),
          TextField(
            controller: _subject,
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
          ownerId: station?.ownerId ?? '',
        );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      showAppSnack(context, 'تم إرسال التذكرة ✅', type: SnackType.success);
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
