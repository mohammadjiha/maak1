import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/ds.dart';
import '../../../stations/domain/station.dart';
import '../../application/admin_providers.dart';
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
