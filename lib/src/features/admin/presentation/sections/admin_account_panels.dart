import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/ds.dart';
import '../../../payments/domain/payment_method_entry.dart';
import '../../../stations/domain/station.dart';
import '../../../support/domain/ticket.dart';
import '../../application/admin_providers.dart';
import '../../domain/admin_doc.dart';
import '../admin_nav.dart';
import '../widgets/admin_ui.dart';
import 'admin_chats_screen.dart';
import 'admin_payments_screen.dart';
import 'admin_reviews_screen.dart';
import 'admin_support_screen.dart';

// لوحات إضافية في صفحة المستخدم: كل ما يخصّه في المنصّة (المحفظة، وسائل
// الدفع، التذاكر، البلاغات، التقييمات، المحادثات) ظاهر للمشرف وقابل للإدارة.

/// المحفظة: الرصيد والمديونية وآخر العمليات وطلبات الإيداع/السحب، مع تعديل
/// الرصيد والمديونية يدوياً.
class AdminWalletPanel extends ConsumerWidget {
  const AdminWalletPanel({super.key, required this.uid});
  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wallet = ref.watch(adminDocProvider('wallets/$uid')).value;
    final txs = ref.watch(adminWalletTxProvider(uid)).value ?? const [];
    final reqs = newestFirst(
        (ref.watch(adminCollectionProvider('walletRequests')).value ??
                const <AdminDoc>[])
            .where((r) => r.str('uid') == uid));

    return AdminPanel(
      title: 'المحفظة',
      icon: Icons.account_balance_wallet_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wallet == null)
            const Text('ما عنده محفظة بعد. أي تعديل رصيد بينشئها.',
                style: TextStyle(color: AppColors.textSecondary))
          else ...[
            AdminInfoRow('الرصيد', adminMoney(wallet.number('balance'), digits: 2),
                valueColor: AppColors.navy),
            AdminInfoRow('رصيد معلّق',
                adminMoney(wallet.number('pendingBalance'), digits: 2)),
            AdminInfoRow('المديونية', adminMoney(walletDebt(wallet), digits: 2),
                valueColor: walletDebt(wallet) > 0 ? AppColors.danger : null),
            AdminInfoRow('رقم المحفظة', wallet.str('publicId'), ltr: true),
            AdminInfoRow('آخر تحديث', adminAgo(wallet.date('updatedAt'))),
          ],
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 4, children: [
            OutlinedButton.icon(
              onPressed: () => _adjust(context, ref),
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: const Text('تعديل الرصيد'),
            ),
            OutlinedButton.icon(
              onPressed: () => _setDebt(context, ref, wallet),
              icon: const Icon(Icons.money_off_rounded, size: 18),
              label: const Text('تعديل المديونية'),
            ),
          ]),
          if (txs.isNotEmpty) ...[
            const Divider(height: 22),
            const Text('آخر العمليات',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
            for (final t in txs.take(10))
              AdminInfoRow(
                '${t.str('type') == 'withdraw' ? 'سحب' : 'إيداع'} · ${adminDateTime(t.date('createdAt'))}'
                    '${t.str('note').isEmpty ? '' : '\n${t.str('note')}'}',
                '${t.str('type') == 'withdraw' ? '-' : '+'}${adminMoney(t.number('amount'), digits: 2)}',
                valueColor: t.str('type') == 'withdraw'
                    ? AppColors.danger
                    : AppColors.success,
              ),
          ],
          if (reqs.isNotEmpty) ...[
            const Divider(height: 22),
            const Text('طلبات الإيداع والسحب',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
            for (final r in reqs.take(10))
              AdminInfoRow(
                '${r.str('type') == 'withdraw' ? 'سحب' : 'إيداع'} ${adminMoney(r.number('amount'))} · ${adminDate(r.date('createdAt'))}',
                switch (r.str('status')) {
                  'approved' => 'مقبول',
                  'rejected' => 'مرفوض',
                  _ => 'معلّق',
                },
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _adjust(BuildContext context, WidgetRef ref) async {
    final amount = TextEditingController();
    final note = TextEditingController();
    var credit = true;
    final save = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            16, 0, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
        child: StatefulBuilder(
          builder: (ctx, setSheet) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('تعديل الرصيد',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              SegmentedTabs(
                labels: const ['إضافة رصيد', 'خصم رصيد'],
                index: credit ? 0 : 1,
                onChanged: (i) => setSheet(() => credit = i == 0),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amount,
                textDirection: TextDirection.ltr,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                decoration: const InputDecoration(labelText: 'المبلغ (د.أ)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: note,
                decoration: const InputDecoration(
                    labelText: 'ملاحظة تظهر بسجل العمليات'),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('حفظ'),
              ),
            ],
          ),
        ),
      ),
    );
    final value = double.tryParse(amount.text.trim()) ?? 0;
    final text = note.text.trim();
    Future.delayed(const Duration(milliseconds: 500), () {
      amount.dispose();
      note.dispose();
    });
    if (save != true || value <= 0 || !context.mounted) return;
    await runAdminAction(
      context,
      () => ref
          .read(adminRepositoryProvider)!
          .adjustWallet(uid, credit ? value : -value, text),
      success: credit ? 'انضاف الرصيد' : 'انخصم الرصيد',
      confirmTitle: credit ? 'إضافة رصيد؟' : 'خصم رصيد؟',
      confirmMessage: adminMoney(value, digits: 2),
      confirmIcon: Icons.account_balance_wallet_rounded,
    );
  }

  Future<void> _setDebt(
      BuildContext context, WidgetRef ref, AdminDoc? wallet) async {
    final v = await promptText(
      context,
      title: 'المديونية الحالية (د.أ)',
      hint: '0 لتصفيرها',
      initial: wallet == null ? '0' : walletDebt(wallet).toStringAsFixed(2),
      maxLines: 1,
    );
    final debt = double.tryParse(v ?? '');
    if (debt == null || debt < 0 || !context.mounted) return;
    await runAdminAction(
      context,
      () => ref.read(adminRepositoryProvider)!.setWalletDebt(uid, debt),
      success: 'تعدّلت المديونية',
    );
  }
}

/// وسائل الدفع المحفوظة للمستخدم، مع حذف أي منها.
class AdminPaymentMethodsPanel extends ConsumerWidget {
  const AdminPaymentMethodsPanel({super.key, required this.uid});
  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = 'users/$uid/paymentMethods';
    final async = ref.watch(adminCollectionProvider(path));
    final repo = ref.read(adminRepositoryProvider)!;
    return AdminPanel(
      title: 'وسائل الدفع',
      icon: Icons.credit_card_rounded,
      child: async.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(8),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (_, _) => const Text('تعذّر تحميل وسائل الدفع'),
        data: (list) => list.isEmpty
            ? const Text('لا وسائل دفع محفوظة',
                style: TextStyle(color: AppColors.textSecondary))
            : Column(children: [
                for (final d in list)
                  Builder(builder: (context) {
                    final m = PaymentMethodEntry.fromMap(d.id, d.data);
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(m.kind.icon, color: AppColors.primary),
                      title: Text(
                          '${m.title.isEmpty ? m.kind.label : m.title}${m.isDefault ? ' (الافتراضية)' : ''}'),
                      subtitle: m.details.isEmpty ? null : Text(m.details),
                      trailing: IconButton(
                        tooltip: 'حذف',
                        icon: const Icon(Icons.delete_outline_rounded,
                            color: AppColors.danger),
                        onPressed: () => runAdminAction(
                          context,
                          () => repo.delete('$path/${d.id}'),
                          success: 'انحذفت وسيلة الدفع',
                          confirmTitle: 'حذف وسيلة الدفع؟',
                          confirmMessage: m.title,
                          destructive: true,
                          confirmIcon: Icons.delete_outline_rounded,
                        ),
                      ),
                    );
                  }),
              ]),
      ),
    );
  }
}

/// نشاط المستخدم في المنصّة: تذاكر الدعم، البلاغات (منه وعليه)، التقييمات
/// التي كتبها، ومحادثاته مع المحطات.
class AdminUserActivityPanels extends ConsumerWidget {
  const AdminUserActivityPanels({super.key, required this.uid});
  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tickets = newestFirst(
        (ref.watch(adminCollectionProvider('tickets')).value ?? const <AdminDoc>[])
            .where((t) =>
                t.str('customerId') == uid || t.str('ownerId') == uid));
    final reports = newestFirst(
        (ref.watch(adminCollectionProvider('reports')).value ?? const <AdminDoc>[])
            .where((r) =>
                r.str('reporterId') == uid || r.str('targetId') == uid));
    final reviews = newestFirst((ref.watch(adminReviewsProvider).value ??
            const <AdminDoc>[])
        .where((r) => r.str('authorId') == uid));
    final chats = (ref.watch(adminStationChatsProvider).value ??
            const <AdminDoc>[])
        .where((c) => c.id == uid)
        .toList();
    final stations = ref.watch(adminStationsProvider).value ?? const <Station>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminPanel(
          title: 'تذاكر الدعم (${tickets.length})',
          icon: Icons.support_agent_rounded,
          child: tickets.isEmpty
              ? const Text('لا تذاكر',
                  style: TextStyle(color: AppColors.textSecondary))
              : Column(children: [
                  for (final d in tickets.take(10))
                    Builder(builder: (context) {
                      final t = Ticket.fromMap(d.id, d.data);
                      return AdminInfoRow(
                        '#${t.number} ${t.subject}',
                        t.status.label,
                        onTap: () => pushAdmin(
                            context, AdminTicketDetailScreen(ticketId: d.id)),
                      );
                    }),
                ]),
        ),
        if (reports.isNotEmpty)
          AdminPanel(
            title: 'البلاغات (${reports.length})',
            icon: Icons.flag_rounded,
            child: Column(children: [
              for (final r in reports.take(10))
                AdminInfoRow(
                  r.str('reporterId') == uid
                      ? 'بلّغ عن: ${r.str('targetName')}'
                      : 'بلاغ عليه: ${r.str('reason')}',
                  switch (r.str('status')) {
                    'resolved' => 'تمت المعالجة',
                    'dismissed' => 'مرفوض',
                    _ => 'جديد',
                  },
                ),
            ]),
          ),
        if (reviews.isNotEmpty) ...[
          SectionHeader(title: 'تقييمات كتبها (${reviews.length})'),
          for (final r in reviews.take(10))
            ReviewAdminCard(
                review: r,
                stationName: adminStationName(stations, r.parentId ?? '')),
        ],
        if (chats.isNotEmpty) ...[
          SectionHeader(title: 'محادثاته مع المحطات (${chats.length})'),
          for (final c in chats)
            AdminStationChatTile(chat: c, stations: stations),
        ],
      ],
    );
  }
}
