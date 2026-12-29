import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../auth/presentation/widgets/auth_scaffold.dart';
import '../application/account_type_providers.dart';
import '../domain/account_type.dart';

/// اختار المستخدم «عميل» ودخل لحساب صاحب محطة (أو العكس). الحساب لم يتغيّر:
/// نوعه ومحطته وطلباته كما هي على الخادم. نوضّح له ذلك ونعرض المتابعة إلى
/// واجهة حسابه الفعلية، أو الخروج لاستخدام رقم أو بريد آخر.
class RoleMismatchScreen extends ConsumerWidget {
  const RoleMismatchScreen({super.key, required this.actual});

  /// نوع الحساب المخزّن في ملفه (المرجع الوحيد للصلاحيات).
  final AccountType actual;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOwner = actual == AccountType.stationOwner;
    return PopScope(
      // الرجوع هنا لا يفتح أي واجهة: يبقى القرار لأحد الزرّين.
      canPop: false,
      child: AuthScaffold(
        centerHeader: true,
        hero: AuthBadge(
          icon: isOwner ? Icons.storefront_rounded : Icons.person_rounded,
        ),
        title: isOwner ? 'هذا حساب صاحب محطة' : 'هذا حساب عميل',
        subtitle: isOwner
            ? 'اخترت «عميل»، لكن هذا الحساب مسجل بصفة صاحب محطة. يمكنك المتابعة إلى حساب محطتك.'
            : 'اخترت «صاحب محطة»، لكن هذا الحساب مسجل بصفة عميل. يمكنك المتابعة إلى حسابك.',
        bottom: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ElevatedButton(
              onPressed: () => ref.read(roleMismatchProvider.notifier).clear(),
              child: Text(
                isOwner ? 'المتابعة إلى حساب محطتي' : 'المتابعة إلى حسابي',
              ),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => ref.read(authRepositoryProvider).signOut(),
              child: const Text('تسجيل الخروج واستخدام حساب آخر'),
            ),
          ],
        ),
        children: const [
          Text(
            'لم يتغيّر شيء في حسابك. لإنشاء حساب من النوع الآخر استخدم رقم '
            'هاتف أو بريداً مختلفاً.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, height: 1.6),
          ),
        ],
      ),
    );
  }
}
