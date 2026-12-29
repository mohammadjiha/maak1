import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/location/location_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_dialogs.dart';
import '../../../core/ui/ds.dart';
import '../../account_type/application/account_type_providers.dart';
import '../../account_type/domain/account_type.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/application/phone_auth_controller.dart';
import '../../auth/presentation/link_phone_screen.dart';
import '../../auth/presentation/widgets/auth_scaffold.dart';
import '../../auth/presentation/widgets/auth_text_field.dart';
import '../../legal/legal_screen.dart';
import '../application/profile_form_controller.dart';
import '../application/profile_providers.dart';
import '../domain/jordan_places.dart';
import 'location_card.dart';

/// "أكمل بياناتك" — تظهر بعد نجاح المصادقة وقبل الدخول للتطبيق،
/// طالما لم يُنشأ ملف المستخدم في Firestore.
class ProfileCompletionScreen extends ConsumerStatefulWidget {
  const ProfileCompletionScreen({super.key});

  @override
  ConsumerState<ProfileCompletionScreen> createState() =>
      _ProfileCompletionScreenState();
}

class _ProfileCompletionScreenState
    extends ConsumerState<ProfileCompletionScreen> {
  final _nameController = TextEditingController();

  bool _agreedToTerms = false;
  bool _locationLoading = false;
  bool _showTermsError = false;

  String? _city;
  String? _district;
  String? _region;
  double? _latitude;
  double? _longitude;
  String? _locationError;

  final _errors = <String, String?>{};

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _requestLocation() async {
    setState(() {
      _locationLoading = true;
      _locationError = null;
    });

    final result =
        await ref.read(locationServiceProvider).requestCurrentPosition();

    if (!mounted) return;
    setState(() {
      _locationLoading = false;
      switch (result) {
        case LocationGranted(:final latitude, :final longitude):
          _latitude = latitude;
          _longitude = longitude;
        case LocationDenied(:final message):
          _locationError = message;
      }
    });
  }

  bool _validate() {
    final name = _nameController.text.trim();

    setState(() {
      _errors['name'] = name.isEmpty
          ? 'أدخل اسمك الكامل.'
          : name.split(RegExp(r'\s+')).length < 2
              ? 'أدخل الاسم الثنائي على الأقل.'
              // نفس حدود قواعد Firestore، وإلا رُفض الحفظ برسالة صلاحيات مبهمة.
              : name.length < 3 || name.length > 80
                  ? 'الاسم يجب أن يكون بين 3 و80 حرفاً.'
                  : null;
      _errors['city'] = _city == null ? 'اختر المحافظة.' : null;
      _errors['district'] = _district == null ? 'اختر اللواء.' : null;
      _errors['region'] = _region == null ? 'اختر المنطقة.' : null;
      // رقم واحد = حساب واحد: حساب البريد يؤكّد رقمه قبل إنشائه.
      _errors['phone'] = _verifiedPhone.isEmpty ? 'أكّد رقم هاتفك أولاً.' : null;
      _showTermsError = !_agreedToTerms;
    });

    return _errors.values.every((error) => error == null) && _agreedToTerms;
  }

  String get _verifiedPhone =>
      ref.read(authRepositoryProvider).currentUserPhone ?? '';

  Future<void> _linkPhone() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const LinkPhoneScreen()),
    );
    if (mounted) setState(() => _errors['phone'] = null);
  }

  /// دخل برقم جديد وعنده حساب سابق بالبريد: نحذف هوية الرقم الفارغة (بلا
  /// ملف) ليبقى الرقم متاحاً للربط بحسابه من «طرق الدخول».
  Future<void> _useEmailAccount() async {
    final confirmed = await confirmAction(
      context,
      title: 'عندك حساب بالبريد؟',
      message: 'ادخل بالبريد وكلمة المرور، ثم اربط هذا الرقم من '
          'حسابي ← طرق الدخول، فيصير دخولك بالطريقتين لنفس الحساب.',
      confirmLabel: 'الدخول بالبريد',
      cancelLabel: 'متابعة الإدخال',
      icon: Icons.alternate_email_rounded,
    );
    if (!confirmed || !mounted) return;
    final auth = ref.read(authRepositoryProvider);
    final uid = auth.currentUserId;
    try {
      if (uid != null &&
          await ref.read(profileRepositoryProvider).fetch(uid) == null) {
        await auth.deleteCurrentUser();
      }
    } catch (_) {
      // تعذّر الحذف: نخرج على الأقل.
    }
    if (auth.currentUserId != null) await auth.signOut();
  }

  Future<void> _submit() async {
    if (!_validate()) return;
    FocusScope.of(context).unfocus();

    final auth = ref.read(authRepositoryProvider);
    // عند النجاح يتغيّر مزوّد الملف الشخصي فينتقل المستخدم تلقائياً للرئيسية.
    await ref.read(profileFormControllerProvider.notifier).submit(
          fullName: _nameController.text.trim(),
          accountType: ref.read(accountTypeProvider) ?? AccountType.customer,
          city: _city!,
          district: _district!,
          region: _region!,
          email: auth.currentUserEmail ?? '',
          phone: auth.currentUserPhone ?? '',
          latitude: _latitude,
          longitude: _longitude,
        );
  }

  /// الرجوع من هنا يعني التراجع عن إنشاء الحساب، فنؤكّد ثم نسجّل الخروج
  /// بدل الخروج من التطبيق.
  Future<void> _confirmCancel() async {
    final shouldCancel = await confirmAction(
      context,
      title: 'إلغاء إنشاء الحساب؟',
      message:
          'لم تُحفظ بياناتك بعد. بالرجوع سيتم تسجيل خروجك وتحتاج لتسجيل الدخول من جديد.',
      confirmLabel: 'رجوع وخروج',
      cancelLabel: 'متابعة الإدخال',
      icon: Icons.logout_rounded,
    );

    if (shouldCancel) {
      await ref.read(authRepositoryProvider).signOut();
    }
  }

  /// تغيير نوع الحساب دون مغادرة الشاشة أو فقدان ما أُدخل.
  Future<void> _changeAccountType() async {
    final current = ref.read(accountTypeProvider) ?? AccountType.customer;
    final selected = await showModalBottomSheet<AccountType>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'اختر نوع الحساب',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              for (final type in AccountType.values) ...[
                _TypeOption(
                  type: type,
                  selected: type == current,
                  onTap: () => Navigator.of(context).pop(type),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      ),
    );

    if (selected != null) {
      await ref.read(accountTypeProvider.notifier).select(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(profileFormControllerProvider);
    // ربط الرقم لا يغيّر حالة الدخول، فنعيد البناء من متحكّم الهاتف.
    ref.watch(phoneAuthControllerProvider);
    final auth = ref.watch(authRepositoryProvider);
    final phone = auth.currentUserPhone ?? '';
    final accountType = ref.watch(accountTypeProvider) ?? AccountType.customer;
    final districts = _city == null
        ? const <String>[]
        : jordanPlaces[_city]!.keys.toList();
    final regions = _city == null || _district == null
        ? const <String>[]
        : jordanPlaces[_city]![_district]!;

    final isOwner = accountType == AccountType.stationOwner;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmCancel();
      },
      child: AuthScaffold(
        onBack: _confirmCancel,
        trailing: const StatusBadge(
          label: 'الخطوة الأخيرة',
          icon: Icons.flag_rounded,
        ),
        hero: const AuthBadge(icon: Icons.badge_outlined),
        title: 'أكمل بياناتك',
        subtitle: isOwner
            ? 'لنُعِدّ حساب محطتك ونبدأ استقبال الطلبات.'
            : 'لنُعِدّ حسابك لتجربة توصيل مياه سلسة.',
        children: [
          _AccountTypeChip(type: accountType, onChange: _changeAccountType),
          const SizedBox(height: 20),
          AuthTextField(
            label: isOwner ? 'اسم صاحب المحطة' : 'الاسم الكامل',
            hint: 'الاسم الأول واسم العائلة، مثال: محمد أحمد',
            controller: _nameController,
            autofillHints: const [AutofillHints.name],
            prefixIcon: Icons.person_outline_rounded,
            textInputAction: TextInputAction.done,
            errorText: _errors['name'],
          ),
          const SizedBox(height: 16),
          _PhoneTile(
            phone: phone,
            errorText: phone.isEmpty ? _errors['phone'] : null,
            onVerify: _linkPhone,
          ),
          if (phone.isNotEmpty && !auth.hasPassword)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: _useEmailAccount,
                child: const Text('عندي حساب سابق بالبريد'),
              ),
            ),
          const SizedBox(height: 22),
          const Text(
            'وين ساكن؟',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'نستخدمها لعرض المحطات اللي بتوصّل لمنطقتك.',
            style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _Dropdown(
                  label: 'المحافظة',
                  hint: 'اختر',
                  value: _city,
                  items: jordanGovernorates,
                  errorText: _errors['city'],
                  onChanged: (value) => setState(() {
                    _city = value;
                    _district = null;
                    _region = null;
                  }),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Dropdown(
                  label: 'اللواء',
                  hint: _city == null ? 'اختر المحافظة أولاً' : 'اختر',
                  value: _district,
                  items: districts,
                  errorText: _errors['district'],
                  onChanged: (value) => setState(() {
                    _district = value;
                    _region = null;
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _Dropdown(
            label: 'المنطقة',
            hint: _district == null ? 'اختر اللواء أولاً' : 'اختر المنطقة',
            value: _region,
            items: regions,
            errorText: _errors['region'],
            onChanged: (value) => setState(() => _region = value),
          ),
          const SizedBox(height: 18),
          LocationCard(
            isLoading: _locationLoading,
            latitude: _latitude,
            longitude: _longitude,
            errorText: _locationError,
            onRequest: _requestLocation,
          ),
          const SizedBox(height: 12),
          _TermsCheckbox(
            value: _agreedToTerms,
            showError: _showTermsError,
            onChanged: (value) => setState(() {
              _agreedToTerms = value;
              if (value) _showTermsError = false;
            }),
          ),
          if (state.hasError) ...[
            const SizedBox(height: 12),
            AuthErrorBanner(message: '${state.error}'),
          ],
          const SizedBox(height: 18),
          LoadingButton(
            label: 'إنشاء الحساب',
            loading: state.isLoading,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

/// رقم الحساب: مؤكَّد برمز، أو زر لتأكيده (من سجّل بالبريد).
class _PhoneTile extends StatelessWidget {
  const _PhoneTile({
    required this.phone,
    required this.errorText,
    required this.onVerify,
  });

  final String phone;
  final String? errorText;
  final VoidCallback onVerify;

  @override
  Widget build(BuildContext context) {
    final verified = phone.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppCard(
          onTap: verified ? null : onVerify,
          borderColor: errorText == null ? null : AppColors.danger,
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const Icon(Icons.phone_outlined, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'رقم الهاتف',
                      style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      verified
                          ? '\u2066$phone\u2069'
                          : 'نرسل لك رمزاً، ويصير دخولك بالرقم أو البريد لنفس الحساب.',
                      style: const TextStyle(
                          fontSize: 12.5, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              verified
                  ? const Icon(Icons.verified_rounded, color: AppColors.primary)
                  : const Text(
                      'تأكيد',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ],
          ),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              errorText!,
              style: const TextStyle(fontSize: 12.5, color: AppColors.danger),
            ),
          ),
      ],
    );
  }
}

/// يذكّر المستخدم بنوع الحساب المختار قبل الحفظ.
class _AccountTypeChip extends StatelessWidget {
  const _AccountTypeChip({required this.type, required this.onChange});

  final AccountType type;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.water50,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              type == AccountType.stationOwner
                  ? Icons.storefront_rounded
                  : Icons.person_rounded,
              size: 21,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'نوع الحساب',
                  style:
                      TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                Text(
                  type.title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          TextButton(onPressed: onChange, child: const Text('تغيير')),
        ],
      ),
    );
  }
}

/// خيار في ورقة تغيير نوع الحساب.
class _TypeOption extends StatelessWidget {
  const _TypeOption({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final AccountType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      color: selected ? AppColors.water50 : AppColors.surface,
      borderColor: selected ? AppColors.primary : null,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(
            type == AccountType.stationOwner
                ? Icons.storefront_rounded
                : Icons.person_rounded,
            color: AppColors.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  type.title,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700),
                ),
                Text(
                  type.description,
                  style: const TextStyle(
                      fontSize: 12.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          if (selected)
            const Icon(Icons.check_circle_rounded, color: AppColors.primary),
        ],
      ),
    );
  }
}

class _Dropdown extends StatelessWidget {
  const _Dropdown({
    required this.label,
    required this.hint,
    required this.value,
    required this.items,
    required this.onChanged,
    this.errorText,
  });

  final String label;
  final String hint;
  final String? value;
  final List<String> items;
  final ValueChanged<String?> onChanged;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: value,
          isExpanded: true,
          dropdownColor: AppColors.surface,
          hint: Text(
            hint,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.textTertiary, fontSize: 14),
          ),
          items: [
            for (final item in items)
              DropdownMenuItem(value: item, child: Text(item)),
          ],
          onChanged: items.isEmpty ? null : onChanged,
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
          borderRadius: AppRadius.control,
          decoration: InputDecoration(
            errorText: errorText,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 14,
            ),
          ),
        ),
      ],
    );
  }
}

class _TermsCheckbox extends StatelessWidget {
  const _TermsCheckbox({
    required this.value,
    required this.showError,
    required this.onChanged,
  });

  final bool value;
  final bool showError;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    void open(Widget screen) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    const link = TextStyle(
      color: AppColors.primary,
      fontWeight: FontWeight.w600,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => onChanged(!value),
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Checkbox(
                  value: value,
                  onChanged: (checked) => onChanged(checked ?? false),
                  isError: showError,
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.5,
                        color: AppColors.textPrimary,
                      ),
                      children: [
                        const TextSpan(text: 'أوافق على '),
                        TextSpan(
                          text: 'شروط الاستخدام',
                          style: link,
                          recognizer: TapGestureRecognizer()
                            ..onTap = () => open(LegalScreen.terms()),
                        ),
                        const TextSpan(text: ' و'),
                        TextSpan(
                          text: 'سياسة الخصوصية',
                          style: link,
                          recognizer: TapGestureRecognizer()
                            ..onTap = () => open(LegalScreen.privacy()),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showError)
          const Padding(
            padding: EdgeInsetsDirectional.only(start: 12),
            child: Text(
              'يجب الموافقة على الشروط للمتابعة.',
              style: TextStyle(color: AppColors.dangerInk, fontSize: 12.5),
            ),
          ),
      ],
    );
  }
}
