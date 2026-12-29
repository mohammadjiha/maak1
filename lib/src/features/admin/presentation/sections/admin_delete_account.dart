import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../profile/application/account_deletion_controller.dart';
import '../../../profile/data/account_purge.dart';
import '../widgets/admin_ui.dart';

/// حذف حساب عميل أو صاحب محطة نهائياً من الإدارة. نفس خطوات حذف صاحب الحساب
/// لنفسه ([AccountPurge])، وحساب الدخول تحذفه دالة onAccountDeleted (Blaze)،
/// أو يُحذف أول ما يحاول صاحبه الدخول.
class AdminDeleteAccountButton extends ConsumerWidget {
  const AdminDeleteAccountButton({
    super.key,
    required this.uid,
    required this.name,
    required this.owner,
    required this.stationId,
  });

  final String uid;
  final String name;
  final bool owner;
  final String stationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return TextButton.icon(
      onPressed: () => _delete(context, ref),
      icon: const Icon(Icons.delete_forever_rounded),
      label: const Text('حذف الحساب نهائياً'),
      style: TextButton.styleFrom(
        foregroundColor: AppColors.danger,
        minimumSize: const Size.fromHeight(48),
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final purge = ref.read(accountPurgeProvider);
    final station = owner && stationId.isNotEmpty ? stationId : null;
    try {
      await purge.ensureNoOpenOrders(uid, stationId: station);
    } on DeletionBlocked catch (e) {
      if (context.mounted) {
        showAppSnack(context, e.message, type: SnackType.error);
      }
      return;
    }
    var debtNote = '';
    if (station != null) {
      final debt = await purge.unpaidCommission(uid, station);
      if (debt > 0.01) {
        debtNote = '\n\nعلى المحطة عمولة غير مسدّدة ${debt.toStringAsFixed(2)} '
            'د.أ، وبتضل مسجلة عليها (الطلبات والتسويات ما بتنحذف).';
      }
    }
    if (!context.mounted) return;
    final ok = await runAdminAction(
      context,
      () async {
        await purge.markDeleted(uid,
            byAdmin: true,
            accountType: owner ? 'station_owner' : 'customer',
            stationId: station);
        await purge.purge(uid, stationId: station);
      },
      success: 'انحذف الحساب نهائياً',
      confirmTitle: 'حذف حساب $name نهائياً؟',
      confirmMessage: 'ينحذف حساب الدخول والاسم والرقم والبريد والعناوين '
          'والصور والمحادثات وتذاكر الدعم'
          '${owner ? ' ومنتجات المحطة ووثائق توثيقها' : ''}. يبقى بدون بياناته: '
          'الطلبات المنتهية ومبالغها'
          '${owner ? ' والعمولات والتسويات، والمحطة مقفلة كسجل مالي' : ''}. '
          'ما في تراجع.$debtNote',
      confirmLabel: 'حذف نهائي',
      destructive: true,
      confirmIcon: Icons.delete_forever_rounded,
    );
    if (ok && context.mounted) Navigator.of(context).maybePop();
  }
}
