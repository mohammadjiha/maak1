import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/location/location_service.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../account_type/application/account_type_providers.dart';
import '../../account_type/domain/account_type.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/presentation/widgets/auth_text_field.dart';
import '../application/profile_form_controller.dart';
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

  void _selectManually() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('اختر المدينة والمنطقة من القائمتين أعلاه.'),
      ),
    );
  }

  bool _validate() {
    final name = _nameController.text.trim();

    setState(() {
      _errors['name'] = name.isEmpty
          ? 'أدخل اسمك الكامل.'
          : name.split(RegExp(r'\s+')).length < 2
              ? 'أدخل الاسم الثنائي على الأقل.'
              : null;
      _errors['city'] = _city == null ? 'اختر المحافظة.' : null;
      _errors['district'] = _district == null ? 'اختر اللواء.' : null;
      _errors['region'] = _region == null ? 'اختر المنطقة.' : null;
      _showTermsError = !_agreedToTerms;
    });

    return _errors.values.every((error) => error == null) && _agreedToTerms;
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
    final shouldCancel = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إلغاء إنشاء الحساب؟'),
        content: const Text(
          'لم تُحفظ بياناتك بعد. بالرجوع سيتم تسجيل خروجك وتحتاج لتسجيل الدخول من جديد.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('متابعة الإدخال'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('رجوع وتسجيل الخروج'),
          ),
        ],
      ),
    );

    if (shouldCancel ?? false) {
      await ref.read(authRepositoryProvider).signOut();
    }
  }

  /// تغيير نوع الحساب دون مغادرة الشاشة أو فقدان ما أُدخل.
  Future<void> _changeAccountType() async {
    final selected = await showModalBottomSheet<AccountType>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'اختر نوع الحساب',
                style: TextStyle(
                  fontSize: context.scale(16),
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            for (final type in AccountType.values)
              ListTile(
                leading: Icon(type.icon, color: AppColors.primary),
                title: Text(type.title),
                subtitle: Text(
                  type.description,
                  style: const TextStyle(fontSize: 12),
                ),
                onTap: () => Navigator.of(context).pop(type),
              ),
            const SizedBox(height: 8),
          ],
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
    final accountType = ref.watch(accountTypeProvider) ?? AccountType.customer;
    final districts = _city == null
        ? const <String>[]
        : jordanPlaces[_city]!.keys.toList();
    final regions = _city == null || _district == null
        ? const <String>[]
        : jordanPlaces[_city]![_district]!;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmCancel();
      },
      child: Scaffold(
      body: SafeArea(
        child: ResponsiveCenter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: context.pagePadding),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(onBack: _confirmCancel),
                  SizedBox(height: context.scale(20)),
                  Text(
                    'خطوة واحدة متبقية',
                    style: TextStyle(
                      fontSize: context.scale(26),
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: context.scale(8)),
                  Text(
                    accountType == AccountType.stationOwner
                        ? 'لنُعِدّ حساب محطتك ونبدأ استقبال الطلبات.'
                        : 'لنُعِدّ حسابك لتجربة توصيل مياه سلسة.',
                    style: TextStyle(
                      fontSize: context.scale(14),
                      color: AppColors.textSecondary,
                    ),
                  ),
                  SizedBox(height: context.scale(20)),
                  _AccountTypeChip(
                    type: accountType,
                    onChange: _changeAccountType,
                  ),
                  SizedBox(height: context.scale(20)),
                  AuthTextField(
                    label: accountType == AccountType.stationOwner
                        ? 'اسم صاحب المحطة'
                        : 'الاسم الكامل',
                    hint: 'أدخل اسمك الثلاثي',
                    controller: _nameController,
                    autofillHints: const [AutofillHints.name],
                    errorText: _errors['name'],
                  ),
                  SizedBox(height: context.scale(16)),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _Dropdown(
                          label: 'المحافظة',
                          hint: 'اختر المحافظة',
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
                          hint: 'اختر اللواء',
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
                  SizedBox(height: context.scale(16)),
                  _Dropdown(
                    label: 'المنطقة',
                    hint: 'اختر المنطقة',
                    value: _region,
                    items: regions,
                    errorText: _errors['region'],
                    onChanged: (value) => setState(() => _region = value),
                  ),
                  SizedBox(height: context.scale(20)),
                  LocationCard(
                    isLoading: _locationLoading,
                    latitude: _latitude,
                    longitude: _longitude,
                    errorText: _locationError,
                    onRequest: _requestLocation,
                    onManual: _selectManually,
                  ),
                  SizedBox(height: context.scale(12)),
                  _TermsCheckbox(
                    value: _agreedToTerms,
                    showError: _showTermsError,
                    onChanged: (value) => setState(() {
                      _agreedToTerms = value;
                      if (value) _showTermsError = false;
                    }),
                  ),
                  if (state.hasError) ...[
                    SizedBox(height: context.scale(12)),
                    Text(
                      '${state.error}',
                      style: TextStyle(
                        color: Colors.red.shade600,
                        fontSize: context.scale(13),
                      ),
                    ),
                  ],
                  SizedBox(height: context.scale(16)),
                  ElevatedButton(
                    onPressed: state.isLoading ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.navy,
                      foregroundColor: Colors.white,
                    ),
                    child: state.isLoading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: Colors.white,
                            ),
                          )
                        : const Text('إنشاء الحساب'),
                  ),
                  SizedBox(height: context.scale(24)),
                ],
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            tooltip: 'رجوع',
            // في RTL زر الرجوع يشير لليمين.
            icon: const Icon(Icons.arrow_forward, color: AppColors.textPrimary),
          ),
          Text(
            'أكمل بياناتك',
            style: TextStyle(
              fontSize: context.scale(16),
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const Spacer(),
          Text(
            'ماءك',
            style: TextStyle(
              fontSize: context.scale(16),
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Icon(type.icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'نوع الحساب: ${type.title}',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          TextButton(
            onPressed: onChange,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primary,
              padding: EdgeInsets.zero,
            ),
            child: const Text('تغيير'),
          ),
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
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
          ),
          items: [
            for (final item in items)
              DropdownMenuItem(value: item, child: Text(item)),
          ],
          onChanged: items.isEmpty ? null : onChanged,
          decoration: InputDecoration(
            errorText: errorText,
            filled: true,
            fillColor: AppColors.surface,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 14,
            ),
            enabledBorder: _border(AppColors.border),
            focusedBorder: _border(AppColors.primary, width: 1.6),
            border: _border(AppColors.border),
          ),
        ),
      ],
    );
  }

  OutlineInputBorder _border(Color color, {double width = 1.2}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: color, width: width),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => onChanged(!value),
          borderRadius: BorderRadius.circular(8),
          child: Row(
            children: [
              Checkbox(
                value: value,
                onChanged: (checked) => onChanged(checked ?? false),
                activeColor: AppColors.primary,
              ),
              Expanded(
                child: Text(
                  'أوافق على الشروط وسياسة الخصوصية',
                  style: TextStyle(
                    fontSize: context.scale(13),
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (showError)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Text(
              'يجب الموافقة على الشروط للمتابعة.',
              style: TextStyle(color: Colors.red.shade600, fontSize: 12),
            ),
          ),
      ],
    );
  }
}
