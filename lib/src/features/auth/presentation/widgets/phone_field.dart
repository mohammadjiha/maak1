import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';

@immutable
class Country {
  const Country({
    required this.name,
    required this.dialCode,
    required this.nationalDigits,
    required this.hint,
  });

  final String name;
  final String dialCode;

  /// عدد الأرقام المطلوب بعد حذف الصفر الأول.
  final int nationalDigits;
  final String hint;
}

const supportedCountries = <Country>[
  Country(
    name: 'الأردن',
    dialCode: '+962',
    nationalDigits: 9,
    hint: '7X XXX XXXX',
  ),
  Country(
    name: 'السعودية',
    dialCode: '+966',
    nationalDigits: 9,
    hint: '5X XXX XXXX',
  ),
  Country(
    name: 'الإمارات',
    dialCode: '+971',
    nationalDigits: 9,
    hint: '5X XXX XXXX',
  ),
];

/// حقل رقم الهاتف مع اختيار مفتاح الدولة.
class PhoneField extends StatelessWidget {
  const PhoneField({
    super.key,
    required this.controller,
    required this.country,
    required this.onCountryChanged,
    this.errorText,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final Country country;
  final ValueChanged<Country> onCountryChanged;
  final String? errorText;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: errorText != null ? Colors.red.shade400 : AppColors.border,
            ),
          ),
          child: Row(
            children: [
              _CountryPicker(value: country, onChanged: onCountryChanged),
              Container(width: 1, height: 28, color: AppColors.border),
              Expanded(
                child: TextField(
                  controller: controller,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.right,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  onSubmitted: (_) => onSubmitted?.call(),
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(country.nationalDigits + 1),
                  ],
                  decoration: InputDecoration(
                    hintText: country.hint,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 16,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 8, right: 4),
            child: Text(
              errorText!,
              style: TextStyle(color: Colors.red.shade600, fontSize: 13),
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
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<Country>(
          value: value,
          borderRadius: BorderRadius.circular(12),
          dropdownColor: AppColors.surface,
          onChanged: (country) {
            if (country != null) onChanged(country);
          },
          items: [
            for (final country in supportedCountries)
              DropdownMenuItem(
                value: country,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      country.dialCode,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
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
