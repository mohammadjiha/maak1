import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ds.dart';
import '../../../account_type/application/account_type_providers.dart';
import '../../../account_type/domain/account_type.dart';
import '../../../drivers/application/driver_signup_intent.dart';

/// نوع الحساب المختار أعلى صفحات الدخول، ليعرف المستخدم في أي مسار هو.
class AccountTypeBadge extends ConsumerWidget {
  const AccountTypeBadge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final type = ref.watch(accountTypeProvider);
    if (type == null) return const SizedBox.shrink();
    final isOwner = type == AccountType.stationOwner;
    if (!isOwner && ref.watch(driverSignupIntentProvider)) {
      return const StatusBadge(
        label: 'مندوب توصيل',
        icon: Icons.delivery_dining_rounded,
      );
    }
    return StatusBadge(
      label: isOwner ? 'حساب صاحب محطة' : 'حساب عميل',
      icon: isOwner ? Icons.storefront_rounded : Icons.person_rounded,
    );
  }
}
