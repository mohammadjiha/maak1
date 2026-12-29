import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../onboarding/application/onboarding_providers.dart';
import '../domain/account_type.dart';

const _kAccountTypeKey = 'account_type';

/// نوع الحساب المحفوظ، أو null إذا لم يختر المستخدم بعد.
final accountTypeProvider =
    NotifierProvider<AccountTypeNotifier, AccountType?>(AccountTypeNotifier.new);

class AccountTypeNotifier extends Notifier<AccountType?> {
  @override
  AccountType? build() {
    final saved = ref.watch(sharedPreferencesProvider).getString(_kAccountTypeKey);
    return AccountType.fromId(saved);
  }

  Future<void> reset() async {
    await ref.read(sharedPreferencesProvider).remove(_kAccountTypeKey);
    state = null;
  }

  Future<void> select(AccountType type) async {
    await ref
        .read(sharedPreferencesProvider)
        .setString(_kAccountTypeKey, type.id);
    state = type;
  }
}

/// اختار المستخدم نوعاً ودخل لحساب مسجّل بالنوع الآخر: نوع الحساب الفعلي
/// (من ملفه على الخادم) لتعرض له شاشة توضيح قبل فتح واجهته. لا يغيّر هذا
/// شيئاً في الحساب؛ هو تنبيه لهذا الدخول فقط ويُمسح بالمتابعة أو الخروج.
final roleMismatchProvider =
    NotifierProvider<RoleMismatchNotifier, AccountType?>(
  RoleMismatchNotifier.new,
);

class RoleMismatchNotifier extends Notifier<AccountType?> {
  @override
  AccountType? build() => null;

  void report(AccountType actual) => state = actual;

  void clear() => state = null;
}
