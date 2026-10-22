import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';

@immutable
class Country {
  const Country({
    required this.name,
    required this.dialCode,
    required this.nationalDigits,
    required this.hint,
    required this.flag,
  });

  final String name;
  final String dialCode;

  /// عدد الأرقام المطلوب بعد حذف الصفر الأول.
  final int nationalDigits;
  final String hint;
  final String flag;
}

const supportedCountries = <Country>[
  Country(
    name: 'الأردن',
    dialCode: '+962',
    nationalDigits: 9,
    hint: '7X XXX XXXX',
    flag: '🇯🇴',
  ),
  Country(
    name: 'السعودية',
    dialCode: '+966',
    nationalDigits: 9,
    hint: '5X XXX XXXX',
    flag: '🇸🇦',
  ),
  Country(
    name: 'الإمارات',
    dialCode: '+971',
    nationalDigits: 9,
    hint: '5X XXX XXXX',
    flag: '🇦🇪',
  ),
];

/// حقل رقم الهاتف مع اختيار مفتاح الدولة — بطاقة بيضاء بظل خفيف يتحوّل
/// إطارها للأزرق عند التركيز وللأحمر عند الخطأ.
class PhoneField extends StatefulWidget {
  const PhoneField({
    super.key,
    required this.controller,
    required this.country,
    required this.onCountryChanged,
    this.errorText,
    this.onSubmitted,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final Country country;
  final ValueChanged<Country> onCountryChanged;
  final String? errorText;
  final VoidCallback? onSubmitted;
  final bool autofocus;

  @override
  State<PhoneField> createState() => _PhoneFieldState();
}

class _PhoneFieldState extends State<PhoneField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasError = widget.errorText != null;
    final focused = _focus.hasFocus;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.control,
            border: Border.all(
              color: hasError
                  ? AppColors.danger
                  : focused
                      ? AppColors.primary
                      : AppColors.border,
              width: hasError || focused ? 1.6 : 1.2,
            ),
            boxShadow: focused ? AppShadows.sm : null,
          ),
          child: Row(
            children: [
              _CountryPicker(
                value: widget.country,
                onChanged: widget.onCountryChanged,
              ),
              Container(width: 1, height: 28, color: AppColors.border),
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  autofocus: widget.autofocus,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.right,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  onSubmitted: (_) => widget.onSubmitted?.call(),
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(
                        widget.country.nationalDigits + 1),
                  ],
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                    color: AppColors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: widget.country.hint,
                    hintStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w400,
                      color: AppColors.textTertiary,
                    ),
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 17,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 8, start: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.error_outline_rounded,
                    size: 16, color: AppColors.danger),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    widget.errorText!,
                    style: const TextStyle(
                        color: AppColors.dangerInk, fontSize: 13, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CountryPicker extends StatelessWidget {
  const _CountryPicker({required this.value, required this.onChanged});

  final Country value;
  final ValueChanged<Country> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 10, end: 4),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<Country>(
          value: value,
          borderRadius: AppRadius.control,
          dropdownColor: AppColors.surface,
          icon: const Icon(Icons.keyboard_arrow_down_rounded,
              color: AppColors.textSecondary),
          onChanged: (country) {
            if (country != null) onChanged(country);
          },
          // في القائمة المفتوحة: العلم والاسم والمفتاح؛ في الحقل: العلم والمفتاح.
          selectedItemBuilder: (_) => [
            for (final country in supportedCountries)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(country.flag, style: const TextStyle(fontSize: 20)),
                  const SizedBox(width: 6),
                  Text(
                    country.dialCode,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
          ],
          items: [
            for (final country in supportedCountries)
              DropdownMenuItem(
                value: country,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(country.flag, style: const TextStyle(fontSize: 20)),
                    const SizedBox(width: 8),
                    Text(country.name),
                    const SizedBox(width: 8),
                    Text(
                      country.dialCode,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// يحوّل ما أدخله المستخدم إلى صيغة E.164 المطلوبة من Firebase.
String toE164(Country country, String input) {
  var digits = input.replaceAll(RegExp(r'\D'), '');
  if (digits.startsWith('0')) digits = digits.substring(1);
  return '${country.dialCode}$digits';
}

/// يتحقق من طول الرقم الوطني؛ يعيد رسالة خطأ أو null.
String? validatePhone(Country country, String input) {
  final digits = input.replaceAll(RegExp(r'\D'), '');
  final national = digits.startsWith('0') ? digits.substring(1) : digits;
  if (national.isEmpty) return 'أدخل رقم هاتفك.';
  if (national.length != country.nationalDigits) {
    return 'رقم الهاتف يجب أن يتكوّن من ${country.nationalDigits} أرقام.';
  }
  return null;
}
