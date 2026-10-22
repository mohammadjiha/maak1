import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/ds.dart';
import '../../../../core/ui/paged_list.dart';
import '../../../stations/domain/station.dart';
import '../../application/admin_providers.dart';
import '../../domain/admin_doc.dart';
import '../admin_nav.dart';
import '../widgets/admin_ui.dart';
import 'admin_stations_screen.dart';

/// كل تقييمات المحطات مع حذف المسيء منها.
class AdminReviewsScreen extends ConsumerStatefulWidget {
  const AdminReviewsScreen({super.key});

  @override
  ConsumerState<AdminReviewsScreen> createState() => _AdminReviewsScreenState();
}

class _AdminReviewsScreenState extends ConsumerState<AdminReviewsScreen> {
  bool _lowOnly = false;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(adminReviewsProvider);
    final all = newestFirst(async.value ?? const []);
    final stations = ref.watch(adminStationsProvider).value ?? const <Station>[];
    final avg = all.isEmpty
        ? 0.0
        : all.fold<double>(0, (s, r) => s + r.number('rating')) / all.length;
    final low = all.where((r) => r.number('rating') <= 2).toList();
    final list = _lowOnly ? low : all;
    final repo = ref.read(adminRepositoryProvider)!;

    String stationName(String? id) =>
        stations.where((s) => s.id == id).firstOrNull?.name ?? 'محطة';

    return AdminPage(
      title: 'التقييمات',
      body: async.hasError && !async.hasValue
          ? const AdminEmptyLine(
              'تعذّر تحميل التقييمات — تأكّد من رفع قواعد Firestore الجديدة',
              icon: Icons.lock_outline)
          : adminPagedBody<AdminDoc>(
              async: async,
              items: list,
              idOf: (r) => '${r.parentId}/${r.id}',
              resetKey: _lowOnly,
              onRefresh: () async => ref.invalidate(adminReviewsProvider),
              header: [
                AdminKpiGrid(children: [
                  AdminKpi(
                      icon: Icons.star_rounded,
                      value: '${all.length}',
                      label: 'إجمالي التقييمات',
                      color: AppColors.star),
                  AdminKpi(
                      icon: Icons.analytics_rounded,
                      value: avg.toStringAsFixed(1),
                      label: 'متوسط التقييم'),
                  AdminKpi(
                      icon: Icons.thumb_down_alt_rounded,
                      value: '${low.length}',
                      label: 'تقييمات سلبية (≤2)',
                      color: AppColors.danger),
                ]),
                const SizedBox(height: 12),
                AdminFilterChips<bool>(
                  options: const [(false, 'كل التقييمات'), (true, 'السلبية فقط')],
                  selected: _lowOnly,
                  onSelected: (v) => setState(() => _lowOnly = v),
                ),
                const SizedBox(height: 10),
              ],
              empty: const AdminEmptyLine('لا تقييمات', icon: Icons.star_outline),
              itemBuilder: (_, r) =>
                  ReviewAdminCard(review: r, stationName: stationName(r.parentId)),
              action: adminDeleteAction<AdminDoc>(
                repo,
                one: 'التقييم',
                many: 'تقييمات',
                canSelect: (r) => r.parentId != null,
                pathOf: (r) => 'stations/${r.parentId}/reviews/${r.id}',
                warning: 'ويُعاد حساب تقييم المحطة تلقائياً.',
              ),
            ),
    );
  }
}

/// بطاقة تقييم مع الحذف (تُستخدم أيضاً في البلاغات).
class ReviewAdminCard extends ConsumerWidget {
  const ReviewAdminCard({
    super.key,
    required this.review,
    required this.stationName,
  });
  final AdminDoc review;
  final String stationName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rating = review.number('rating');
    return AppCard(
      margin: PagedItemScope.inList(context)
          ? EdgeInsets.zero
          : const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            InitialAvatar(review.str('authorName', const ['userName']), size: 36),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      review.str('authorName', const ['userName']).isEmpty
                          ? 'عميل'
                          : review.str('authorName', const ['userName']),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  InkWell(
                    onTap: review.parentId == null
                        ? null
                        : () => pushAdmin(context,
                            AdminStationDetailScreen(stationId: review.parentId!)),
                    child: Text('$stationName · ${adminDate(review.date('createdAt'))}',
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.primary)),
                  ),
                ],
              ),
            ),
            Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 1; i <= 5; i++)
                Icon(
                  rating >= i ? Icons.star_rounded : Icons.star_outline_rounded,
                  size: 16,
                  color: AppColors.star,
                ),
            ]),
          ]),
          if (review.str('comment', const ['text']).isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(review.str('comment', const ['text']),
                style: const TextStyle(height: 1.6, color: AppColors.textSecondary)),
          ],
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: review.parentId == null
                  ? null
                  : () => runAdminAction(
                        context,
                        () => ref
                            .read(adminRepositoryProvider)!
                            .delete('stations/${review.parentId}/reviews/${review.id}'),
                        success: 'حُذف التقييم',
                        confirmTitle: 'حذف هذا التقييم؟',
                        confirmMessage: 'لا يمكن التراجع، ويُعاد حساب تقييم المحطة.',
                        destructive: true,
                        confirmIcon: Icons.delete_outline_rounded,
                      ),
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              label: const Text('حذف'),
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            ),
          ),
        ],
      ),
    );
  }
}

StatusBadge reviewToneBadge(double rating) => rating <= 2
    ? const StatusBadge(label: 'سلبي', tone: BadgeTone.danger)
    : const StatusBadge(label: 'إيجابي', tone: BadgeTone.success);
