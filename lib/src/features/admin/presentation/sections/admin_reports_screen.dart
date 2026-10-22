import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/ds.dart';
import '../../../stations/domain/station.dart';
import '../../application/admin_providers.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_doc.dart';
import '../admin_nav.dart';
import '../widgets/admin_ui.dart';
import 'admin_reviews_screen.dart';
import 'admin_users_screen.dart';

const _types = {
  'review': ('تقييم', Icons.star_rounded),
  'chat': ('محادثة', Icons.chat_bubble_rounded),
  'user': ('مستخدم', Icons.person_rounded),
};

/// بلاغات المحتوى من المستخدمين (متطلّب App Store للمحتوى الذي ينشئه
/// المستخدمون): مراجعة، حذف المحتوى، أو حظر صاحبه.
class AdminReportsScreen extends ConsumerStatefulWidget {
  const AdminReportsScreen({super.key});

  @override
  ConsumerState<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends ConsumerState<AdminReportsScreen> {
  String _filter = 'open';

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(adminCollectionProvider('reports'));
    final reports = newestFirst(async.value ?? const []);
    String st(AdminDoc r) => r.str('status').isEmpty ? 'open' : r.str('status');
    final list = reports
        .where((r) => _filter == 'all' || st(r) == _filter)
        .toList();
    final repo = ref.read(adminRepositoryProvider)!;

    return AdminPage(
      title: 'البلاغات',
      subtitle: '${reports.where((r) => st(r) == 'open').length} بلاغ جديد',
      body: adminPagedBody<AdminDoc>(
        async: async,
        items: list,
        idOf: (r) => r.id,
        resetKey: _filter,
        onRetry: () => ref.invalidate(adminCollectionProvider('reports')),
        onRefresh: () async =>
            ref.invalidate(adminCollectionProvider('reports')),
        header: [
          AdminFilterChips<String>(
            options: const [
              ('open', 'جديدة'),
              ('resolved', 'تمت معالجتها'),
              ('dismissed', 'مرفوضة'),
              ('all', 'الكل'),
            ],
            selected: _filter,
            onSelected: (f) => setState(() => _filter = f),
          ),
          const SizedBox(height: 10),
        ],
        empty: const AdminEmptyLine('لا بلاغات هنا', icon: Icons.flag_outlined),
        itemBuilder: (_, r) => _ReportCard(report: r, status: st(r)),
        action: adminDeleteAction<AdminDoc>(
          repo,
          one: 'البلاغ',
          many: 'بلاغات',
          pathOf: (r) => 'reports/${r.id}',
          warning: 'ينحذف البلاغ فقط، والمحتوى المبلَّغ عنه بيضل كما هو.',
        ),
      ),
    );
  }
}

class _ReportCard extends ConsumerWidget {
  const _ReportCard({required this.report, required this.status});
  final AdminDoc report;
  final String status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(adminRepositoryProvider)!;
    final users = ref.watch(adminUsersByIdProvider);
    final type = _types[report.str('type')] ?? ('محتوى', Icons.flag_rounded);
    final reporter = users[report.str('reporterId')]?.str('fullName') ?? '';
    final targetId = report.str('targetId');

    // التقييم المبلَّغ عنه (معرّفه = معرّف الطلب) من بين كل التقييمات.
    final review = report.str('type') == 'review'
        ? (ref.watch(adminReviewsProvider).value ?? const [])
            .where((r) => r.id == targetId)
            .firstOrNull
        : null;
    final stations = ref.watch(adminStationsProvider).value ?? const <Station>[];

    Future<void> setStatus(String s, String msg) => runAdminAction(
          context,
          () => repo.merge('reports/${report.id}', {
            'status': s,
            'handledAt': AdminRepository.serverTime,
          }),
          success: msg,
        );

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            IconSquare(type.$2, color: AppColors.danger),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('بلاغ عن ${type.$1}: ${report.str('targetName')}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(
                      '${reporter.isEmpty ? 'مستخدم' : reporter} · ${adminAgo(report.date('createdAt'))}',
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.textSecondary)),
                ],
              ),
            ),
            StatusBadge(
              label: switch (status) {
                'resolved' => 'تمت المعالجة',
                'dismissed' => 'مرفوض',
                _ => 'جديد',
              },
              tone: switch (status) {
                'resolved' => BadgeTone.success,
                'dismissed' => BadgeTone.neutral,
                _ => BadgeTone.danger,
              },
            ),
          ]),
          const SizedBox(height: 8),
          Text('السبب: ${report.str('reason')}',
              style: const TextStyle(fontSize: 13.5)),
          if (review != null) ...[
            const SizedBox(height: 10),
            ReviewAdminCard(
              review: review,
              stationName: stations
                      .where((s) => s.id == review.parentId)
                      .firstOrNull
                      ?.name ??
                  'محطة',
            ),
          ],
          const SizedBox(height: 6),
          Wrap(spacing: 4, children: [
            if (report.str('type') == 'user' && targetId.isNotEmpty)
              TextButton.icon(
                onPressed: () =>
                    pushAdmin(context, AdminUserDetailScreen(uid: targetId)),
                icon: const Icon(Icons.person_search_rounded, size: 18),
                label: const Text('فتح المستخدم'),
              ),
            if (status == 'open') ...[
              TextButton.icon(
                onPressed: () => setStatus('resolved', 'عولج البلاغ'),
                icon: const Icon(Icons.task_alt_rounded, size: 18),
                label: const Text('تمت المعالجة'),
              ),
              TextButton.icon(
                onPressed: () => setStatus('dismissed', 'رُفض البلاغ'),
                icon: const Icon(Icons.do_not_disturb_alt_rounded, size: 18),
                label: const Text('رفض البلاغ'),
                style: TextButton.styleFrom(
                    foregroundColor: AppColors.textSecondary),
              ),
            ],
          ]),
        ],
      ),
    );
  }
}
