import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/ds.dart';
import '../../../stations/domain/station.dart';
import '../../../subscriptions/domain/plan.dart' show kTrialPlanId;
import '../../application/admin_providers.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_doc.dart';
import '../admin_nav.dart';
import '../widgets/admin_ui.dart';
import 'admin_chats_screen.dart';
import 'admin_payments_screen.dart';
import 'admin_reviews_screen.dart';
import 'admin_users_screen.dart';

// لوحات إضافية في صفحة المحطة: المنتجات بإدارة كاملة، التقييمات، محادثات
// العملاء، والاشتراك ومحفظة المالك.

/// منتجات المحطة: تعديل الاسم والسعر والإظهار والتوفّر، أو الحذف.
class AdminProductsPanel extends ConsumerWidget {
  const AdminProductsPanel({super.key, required this.stationId});
  final String stationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = 'stations/$stationId/products';
    final async = ref.watch(adminCollectionProvider(path));
    return AdminPanel(
      title: 'المنتجات',
      icon: Icons.inventory_2_outlined,
      child: async.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(12),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (_, _) => const Text('تعذّر تحميل المنتجات'),
        data: (list) => list.isEmpty
            ? const Text('لم تُضف منتجات بعد',
                style: TextStyle(color: AppColors.textSecondary))
            : Column(children: [
                const Text('اضغط على أي منتج لتعديله أو حذفه.',
                    style: TextStyle(
                        fontSize: 12, color: AppColors.textSecondary)),
                for (final p in list)
                  AdminInfoRow(
                    [
                      p.str('name'),
                      if (!p.flag('published', fallback: true)) '(مخفي)',
                      if (!p.flag('isAvailable', fallback: true)) '(غير متوفّر)',
                    ].join(' '),
                    adminMoney(p.number('price'), digits: 2),
                    onTap: () => _edit(context, ref, '$path/${p.id}', p),
                  ),
              ]),
      ),
    );
  }

  Future<void> _edit(
      BuildContext context, WidgetRef ref, String path, AdminDoc p) async {
    final name = TextEditingController(text: p.str('name'));
    final price = TextEditingController(
        text: p.number('price').toStringAsFixed(2));
    var published = p.flag('published', fallback: true);
    var available = p.flag('isAvailable', fallback: true);
    final result = await showModalBottomSheet<String>(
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
              const Text('تعديل المنتج',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'اسم المنتج')),
              const SizedBox(height: 10),
              TextField(
                controller: price,
                textDirection: TextDirection.ltr,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                decoration: const InputDecoration(labelText: 'السعر (د.أ)'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('ظاهر للعملاء'),
                value: published,
                onChanged: (v) => setSheet(() => published = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('متوفّر'),
                value: available,
                onChanged: (v) => setSheet(() => available = v),
              ),
              const SizedBox(height: 6),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, 'save'),
                child: const Text('حفظ'),
              ),
              TextButton.icon(
                onPressed: () => Navigator.pop(ctx, 'delete'),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('حذف المنتج'),
                style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              ),
            ],
          ),
        ),
      ),
    );
    final newName = name.text.trim();
    final newPrice = double.tryParse(price.text.trim());
    Future.delayed(const Duration(milliseconds: 500), () {
      name.dispose();
      price.dispose();
    });
    if (result == null || !context.mounted) return;
    final repo = ref.read(adminRepositoryProvider)!;
    if (result == 'delete') {
      await runAdminAction(
        context,
        () => repo.delete(path),
        success: 'انحذف المنتج',
        confirmTitle: 'حذف هذا المنتج نهائياً؟',
        confirmMessage: p.str('name'),
        confirmLabel: 'حذف نهائي',
        destructive: true,
        confirmIcon: Icons.delete_outline_rounded,
      );
      return;
    }
    await runAdminAction(
      context,
      () => repo.merge(path, {
        if (newName.isNotEmpty) 'name': newName,
        if (newPrice != null && newPrice >= 0) 'price': newPrice,
        'published': published,
        'isAvailable': available,
      }),
      success: 'حُفظ المنتج',
    );
  }
}

/// الاشتراك ومحفظة المالك (الرصيد والمديونية) باختصار، مع رابط لملفه.
class AdminStationAccountPanel extends ConsumerWidget {
  const AdminStationAccountPanel({super.key, required this.station});
  final Station station;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ownerId = station.ownerId;
    final subs = newestFirst(
        (ref.watch(adminCollectionProvider('subscriptions')).value ??
                const <AdminDoc>[])
            .where((s) =>
                s.str('stationId') == station.id ||
                (ownerId.isNotEmpty && s.str('ownerId') == ownerId)));
    final sub = subs.firstOrNull;
    final wallet = ownerId.isEmpty
        ? null
        : ref.watch(adminDocProvider('wallets/$ownerId')).value;

    return AdminPanel(
      title: 'الاشتراك والمحفظة',
      icon: Icons.workspace_premium_outlined,
      child: Column(children: [
        AdminInfoRow('الباقة', sub?.str('planName') ?? 'بلا اشتراك'),
        if (sub != null) ...[
          AdminInfoRow('الحالة', sub.str('status')),
          AdminInfoRow('ينتهي', adminDate(sub.date('expiresAt'))),
        ],
        _FreeTrialControl(station: station, trial: subs
            .where((s) => s.flag('isTrial'))
            .firstOrNull),
        AdminInfoRow('رصيد المالك',
            wallet == null ? 'لا محفظة' : adminMoney(wallet.number('balance'), digits: 2)),
        AdminInfoRow(
          'المديونية',
          wallet == null ? '' : adminMoney(walletDebt(wallet), digits: 2),
          valueColor:
              wallet != null && walletDebt(wallet) > 0 ? AppColors.danger : null,
        ),
        if (ownerId.isNotEmpty)
          AdminInfoRow('إدارة المحفظة والحساب', 'ملف المالك',
              onTap: () =>
                  pushAdmin(context, AdminUserDetailScreen(uid: ownerId))),
      ]),
    );
  }
}

/// التجربة المجانية للمحطة: المشرف يفعّلها بمدة يختارها، فتنضاف للمحطة
/// «باقة» مجانية نشطة وتُعامَل كمشتركة لحد ما تخلص. بعد التفعيل يظهر «تم».
class _FreeTrialControl extends ConsumerWidget {
  const _FreeTrialControl({required this.station, required this.trial});
  final Station station;
  final AdminDoc? trial;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(adminRepositoryProvider)!;
    final t = trial;
    if (t == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: OutlinedButton.icon(
          onPressed: () => _activate(context, repo),
          icon: const Icon(Icons.card_giftcard_rounded),
          label: const Text('تفعيل التجربة المجانية'),
          style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(46)),
        ),
      );
    }

    final ends = t.date('expiresAt');
    final running = ends == null || ends.isAfter(DateTime.now());
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: AppColors.successSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle_rounded, color: AppColors.successInk),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('التجربة المجانية: تم ✓',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.successInk)),
                Text(
                  running
                      ? 'فعّالة لحد ${adminDate(ends)}'
                      : 'خلصت بتاريخ ${adminDate(ends)}',
                  style: const TextStyle(
                      fontSize: 12.5, color: AppColors.successInk),
                ),
              ],
            ),
          ),
          if (running)
            TextButton(
              onPressed: () => runAdminAction(
                context,
                () => repo.delete('subscriptions/${t.id}'),
                success: 'انلغت التجربة المجانية',
                confirmTitle: 'إلغاء التجربة المجانية؟',
                confirmMessage: 'المحطة ${station.name} بترجع بدون اشتراك.',
                destructive: true,
                confirmIcon: Icons.card_giftcard_rounded,
              ),
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              child: const Text('إلغاء'),
            ),
        ],
      ),
    );
  }

  Future<void> _activate(BuildContext context, AdminRepository repo) async {
    var days = 30;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: StatefulBuilder(
          builder: (ctx, setSheet) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('تفعيل التجربة المجانية',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(
                'المحطة ${station.name} بتصير مشتركة مجاناً طول مدة التجربة.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),
              AdminFilterChips<int>(
                options: const [
                  (7, '7 أيام'),
                  (14, '14 يوم'),
                  (30, 'شهر'),
                  (60, 'شهرين'),
                  (90, '3 شهور'),
                ],
                selected: days,
                onSelected: (d) => setSheet(() => days = d),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.card_giftcard_rounded),
                label: const Text('تفعيل'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final expires = DateTime.now().add(Duration(days: days));
    await runAdminAction(
      context,
      () => repo.add('subscriptions', {
        'ownerId': station.ownerId,
        'stationId': station.id,
        'stationName': station.name,
        'planId': kTrialPlanId,
        'planName': 'تجربة مجانية',
        'price': 0,
        'durationDays': days,
        'autoRenew': false,
        'isTrial': true,
        'status': 'active',
        'createdAt': AdminRepository.serverTime,
        'expiresAt': Timestamp.fromDate(expires),
      }),
      success: 'تفعّلت التجربة المجانية لمدة $days يوم',
    );
  }
}

/// تقييمات المحطة ومحادثات عملائها.
class AdminStationActivityPanels extends ConsumerWidget {
  const AdminStationActivityPanels({super.key, required this.stationId});
  final String stationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stations = ref.watch(adminStationsProvider).value ?? const <Station>[];
    final name = adminStationName(stations, stationId);
    final reviews = newestFirst(
        (ref.watch(adminReviewsProvider).value ?? const <AdminDoc>[])
            .where((r) => r.parentId == stationId));
    final chats = (ref.watch(adminStationChatsProvider).value ??
            const <AdminDoc>[])
        .where((c) => c.parentId == stationId)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: 'محادثات العملاء (${chats.length})'),
        if (chats.isEmpty)
          const AdminEmptyLine('لا محادثات مع هذه المحطة')
        else
          for (final c in chats.take(20))
            AdminStationChatTile(chat: c, stations: stations),
        SectionHeader(title: 'التقييمات (${reviews.length})'),
        if (reviews.isEmpty)
          const AdminEmptyLine('لا تقييمات بعد')
        else
          for (final r in reviews.take(20))
            ReviewAdminCard(review: r, stationName: name),
      ],
    );
  }
}
