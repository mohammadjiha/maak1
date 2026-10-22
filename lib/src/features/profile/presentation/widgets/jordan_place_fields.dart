import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/jordan_places.dart';

/// المحافظة ← اللواء ← المنطقة من القوائم الرسمية: نفس طريقة الاختيار عند
/// العميل وصاحب المحطة والمشرف، فلا تختلف كتابة المكان من شاشة لأخرى.
///
/// [onChanged] يعيد القيم الثلاث معاً؛ تغيير المحافظة يمسح اللواء والمنطقة،
/// وتغيير اللواء يمسح المنطقة.
class JordanPlaceFields extends StatelessWidget {
  const JordanPlaceFields({
    super.key,
    required this.city,
    required this.district,
    required this.region,
    required this.onChanged,
    this.cityError,
    this.districtError,
    this.regionError,
    this.labels = const ('المحافظة', 'اللواء', 'المنطقة'),
  });

  final String? city;
  final String? district;
  final String? region;
  final void Function(String? city, String? district, String? region)
      onChanged;
  final String? cityError;
  final String? districtError;
  final String? regionError;
  final (String, String, String) labels;

  @override
  Widget build(BuildContext context) {
    final districts =
        city == null ? const <String>[] : jordanPlaces[city]?.keys.toList() ?? const <String>[];
    final regions = city == null || district == null
        ? const <String>[]
        : jordanPlaces[city]?[district] ?? const <String>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: PlaceDropdown(
                label: labels.$1,
                hint: 'اختر ${labels.$1}',
                value: city,
                items: jordanGovernorates,
                errorText: cityError,
                onChanged: (v) => onChanged(v, null, null),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: PlaceDropdown(
                label: labels.$2,
                hint: city == null ? 'اختر ${labels.$1} أولاً' : 'اختر ${labels.$2}',
                value: district,
                items: districts,
                errorText: districtError,
                onChanged: (v) => onChanged(city, v, null),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        PlaceDropdown(
          label: labels.$3,
          hint: district == null ? 'اختر ${labels.$2} أولاً' : 'اختر ${labels.$3}',
          value: region,
          items: regions,
          errorText: regionError,
          onChanged: (v) => onChanged(city, district, v),
        ),
      ],
    );
  }
}

/// قائمة منسدلة بتصميم حقول التطبيق.
class PlaceDropdown extends StatelessWidget {
  const PlaceDropdown({
    super.key,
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
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: items.contains(value) ? value : null,
          isExpanded: true,
          dropdownColor: AppColors.surface,
          menuMaxHeight: 360,
          hint: Text(
            hint,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 13.5),
          ),
          items: [
            for (final item in items)
              DropdownMenuItem(
                value: item,
                child: Text(item, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: items.isEmpty ? null : onChanged,
          decoration: InputDecoration(
            errorText: errorText,
            errorMaxLines: 2,
            filled: true,
            fillColor: AppColors.surface,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          ),
        ),
      ],
    );
  }
}
