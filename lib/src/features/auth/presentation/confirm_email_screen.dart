import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/auth_providers.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/confirm_email_card.dart';

/// العميل لا يدخل التطبيق قبل تأكيد بريده (والقواعد ترفض طلباته قبل ذلك).
class ConfirmEmailScreen extends ConsumerWidget {
  const ConfirmEmailScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AuthScaffold(
      centerHeader: true,
      hero: const AuthBadge(icon: Icons.mark_email_unread_outlined),
      title: 'أكّد بريدك',
      subtitle: 'خطوة أخيرة قبل أن تبدأ الطلب من غيث.',
      bottom: TextButton(
        onPressed: () => ref.read(authRepositoryProvider).signOut(),
        child: const Text('البريد غلط؟ استخدم بريداً آخر'),
      ),
      children: [
        ConfirmEmailCard(
          note: 'تُفتح لك المحطات فور تأكيده.',
          onConfirmed: () async =>
              ref.read(emailConfirmedProvider.notifier).markConfirmed(),
        ),
      ],
    );
  }
}
