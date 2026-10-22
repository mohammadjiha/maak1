import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/ds.dart';
import '../../application/admin_providers.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_doc.dart';
import '../admin_nav.dart';
import '../widgets/admin_ui.dart';
import 'admin_users_screen.dart';

double walletDebt(AdminDoc w) {
  final dues = w.map('dues');
  final d = dues['currentDebt'];
  if (d is num) return d.toDouble();
  return w.number('debt');
}

/// المحافظ وطلبات الإيداع/السحب: الموافقة تُطبَّق ذرّياً على الرصيد.
class AdminPaymentsScreen extends ConsumerStatefulWidget {
  const AdminPaymentsScreen({super.key});

  @override
  ConsumerState<AdminPaymentsScreen> createState() =>
      _AdminPaymentsScreenState();
}

class _AdminPaymentsScreenState extends ConsumerState<AdminPaymentsScreen> {
  int _tab = 0; // 0 طلبات، 1 محافظ، 2 سجل الطلبات

  @override
  Widget build(BuildContext context) {
    final walletsAsync = ref.watch(adminCollectionProvider('wallets'));
    final reqsAsync = ref.watch(adminCollectionProvider('walletRequests'));
    final wallets = walletsAsync.value ?? const <AdminDoc>[];
    final reqs = newestFirst(reqsAsync.value ?? const []);
    final users = ref.watch(adminUsersByIdProvider);
    final pending = reqs.where((r) => r.str('status') == 'pending').toList();
    final totalBalance = wallets.fold<double>(0, (s, w) => s + w.number('balance'));
    final totalDebt = wallets.fold<double>(0, (s, w) => s + walletDebt(w));
    final repo = ref.read(adminRepositoryProvider)!;

    String nameOf(String uid) {
      final u = users[uid];
      return u == null || u.str('fullName').isEmpty
          ? (uid.length > 6 ? uid.substring(0, 6) : uid)
          : u.str('fullName');
    }

    final items = switch (_tab) {
      0 => pending,
      1 => [...wallets]
        ..sort((a, b) => b.number('balance').compareTo(a.number('balance'))),
      _ => reqs,
    };

    return AdminPage(
      title: 'المدفوعات والمحافظ',
      body: adminPagedBody<AdminDoc>(
        async: _tab == 1 ? walletsAsync : reqsAsync,
        items: items,
        idOf: (d) => d.id,
        resetKey: _tab,
        header: [
          AdminKpiGrid(children: [
            AdminKpi(
                icon: Icons.account_balance_wallet_rounded,
                value: '${wallets.length}',
                label: 'محافظ نشطة'),
            AdminKpi(
                icon: Icons.savings_rounded,
                value: adminMoney(totalBalance),
                label: 'إجمالي الأرصدة',
                color: AppColors.success),
            AdminKpi(
                icon: Icons.warning_amber_rounded,
                value: adminMoney(totalDebt),
                label: 'إجمالي المديونيات',
                color: AppColors.danger),
            AdminKpi(
                icon: Icons.hourglass_top_rounded,
                value: '${pending.length}',
                label: 'طلبات معلّقة',
                color: AppColors.warning),
          ]),
          const SizedBox(height: 14),
          SegmentedTabs(
            labels: [
              'بانتظار الموافقة (${pending.length})',
              'المحافظ',
              'السجل',
            ],
            index: _tab,
            onChanged: (i) => setState(() => _tab = i),
          ),
          const SizedBox(height: 12),
          if (_tab == 0)
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: AppColors.warningSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(children: [
                Icon(Icons.info_outline_rounded,
                    color: AppColors.warning, size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'تحقّق من وصول التحويل فعلياً لحسابك قبل الموافقة على أي إيداع.',
                    style:
                        TextStyle(fontSize: 12.5, color: AppColors.warningInk),
                  ),
                ),
              ]),
            ),
        ],
        empty: switch (_tab) {
          0 => const AdminEmptyLine('لا طلبات معلّقة',
              icon: Icons.task_alt_rounded),
          1 => const AdminEmptyLine('لا محافظ بعد'),
          _ => const AdminEmptyLine('لا طلبات بعد'),
        },
        itemBuilder: (context, d) => switch (_tab) {
          0 => _RequestCard(request: d, name: nameOf(d.str('uid'))),
          1 => AdminListTile(
              leading: InitialAvatar(nameOf(d.id)),
              title: nameOf(d.id),
              subtitle:
                  'مديونية: ${adminMoney(walletDebt(d))} · آخر تحديث ${adminAgo(d.date('updatedAt'))}',
              trailing: Text(adminMoney(d.number('balance')),
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: AppColors.navy)),
              onTap: () => pushAdmin(context, AdminUserDetailScreen(uid: d.id)),
            ),
          _ => AdminListTile(
              leading: IconSquare(
                d.str('type') == 'withdraw'
                    ? Icons.north_east_rounded
                    : Icons.south_west_rounded,
                color: d.str('type') == 'withdraw'
                    ? AppColors.danger
                    : AppColors.success,
              ),
              title:
                  '${d.str('type') == 'withdraw' ? 'سحب' : 'إيداع'} ${adminMoney(d.number('amount'))}',
              subtitle:
                  '${nameOf(d.str('uid'))} · ${adminDateTime(d.date('createdAt'))}',
              trailing: switch (d.str('status')) {
                'approved' =>
                  const StatusBadge(label: 'مقبول', tone: BadgeTone.success),
                'rejected' =>
                  const StatusBadge(label: 'مرفوض', tone: BadgeTone.danger),
                _ => const StatusBadge(label: 'معلّق', tone: BadgeTone.warning),
              },
            ),
        },
        // حذف سجلات الطلبات المعالَجة فقط؛ المعلّقة تُقبل أو تُرفض،
        // والمحافظ لا تُحذف (أرصدة حقيقية).
        action: _tab == 2
            ? adminDeleteAction<AdminDoc>(
                repo,
                one: 'سجل الطلب',
                many: 'سجلات',
                canSelect: (r) => r.str('status') != 'pending',
                pathOf: (r) => 'walletRequests/${r.id}',
                warning: 'الرصيد نفسه ما بيتأثر؛ ينحذف السجل فقط.',
              )
            : null,
      ),
    );
  }
}

class _RequestCard extends ConsumerWidget {
  const _RequestCard({required this.request, required this.name});
  final AdminDoc request;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(adminRepositoryProvider)!;
    final isWithdraw = request.str('type') == 'withdraw';
    final amount = request.number('amount');
    final label = isWithdraw ? 'سحب' : 'إيداع';

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            IconSquare(
              isWithdraw ? Icons.north_east_rounded : Icons.south_west_rounded,
              color: isWithdraw ? AppColors.danger : AppColors.success,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$label ${adminMoney(amount, digits: 2)}',
                      style: const TextStyle(
                          fontSize: 15.5, fontWeight: FontWeight.w700)),
                  Text('$name · ${adminDateTime(request.date('createdAt'))}',
                      style: const TextStyle(
                          fontSize: 12.5, color: AppColors.textSecondary)),
                ],
              ),
            ),
          ]),
          if (request.str('note').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('ملاحظة: ${request.str('note')}',
                style: const TextStyle(fontSize: 13)),
          ],
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => runAdminAction(
                  context,
                  () => repo.merge('walletRequests/${request.id}', {
                    'status': 'rejected',
                    'processedAt': AdminRepository.serverTime,
                  }),
                  success: 'رُفض الطلب',
                  confirmTitle: 'رفض طلب ال$label؟',
                  confirmMessage: '$name — ${adminMoney(amount, digits: 2)}',
                  destructive: true,
                  confirmIcon: Icons.cancel_outlined,
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  minimumSize: const Size.fromHeight(46),
                ),
                child: const Text('رفض'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: ElevatedButton(
                onPressed: () => runAdminAction(
                  context,
                  () => repo.approveWalletRequest(request.id),
                  success: 'تمت الموافقة وتحديث الرصيد',
                  confirmTitle: 'تأكيد $label ${adminMoney(amount, digits: 2)}؟',
                  confirmMessage: isWithdraw
                      ? 'سيُخصم المبلغ من رصيد $name.'
                      : 'تأكّد من وصول التحويل. سيُضاف المبلغ لرصيد $name.',
                  confirmIcon: Icons.check_circle_outline_rounded,
                ),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  backgroundColor: AppColors.successInk,
                ),
                child: const Text('موافقة'),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}
