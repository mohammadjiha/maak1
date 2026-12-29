import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/map/app_map_layers.dart';
import '../../../core/location/location_service.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_errors.dart';
import '../../../core/ui/app_snack.dart';
import '../../auth/presentation/widgets/auth_text_field.dart';
import '../../profile/application/profile_providers.dart';
import '../../profile/domain/jordan_place_match.dart';
import '../../profile/domain/jordan_places.dart';
import '../application/address_providers.dart';
import '../data/geocoding_service.dart';
import '../domain/address.dart';
import '../../../core/persistence/form_draft.dart';
import '../../../core/persistence/local_store.dart';

/// إضافة عنوان أو تعديله. يُمرَّر [existing] عند التعديل.
class AddressFormScreen extends ConsumerStatefulWidget {
  const AddressFormScreen({super.key, this.existing});

  final Address? existing;

  @override
  ConsumerState<AddressFormScreen> createState() => _AddressFormScreenState();
}

class _AddressFormScreenState extends ConsumerState<AddressFormScreen>
    with FormDraftMixin<AddressFormScreen> {
  late final _label = TextEditingController(text: widget.existing?.label ?? '');
  late final _street =
      TextEditingController(text: widget.existing?.street ?? '');
  late final _building =
      TextEditingController(text: widget.existing?.building ?? '');
  late final _floor = TextEditingController(text: widget.existing?.floor ?? '');
  late final _apartment =
      TextEditingController(text: widget.existing?.apartment ?? '');
  late final _landmark =
      TextEditingController(text: widget.existing?.landmark ?? '');
  late final _phone = TextEditingController(text: widget.existing?.phone ?? '');

  late String? _city = widget.existing?.city;
  late String? _district = widget.existing?.district;
  late String? _region = widget.existing?.region;
  late double? _latitude = widget.existing?.latitude;
  late double? _longitude = widget.existing?.longitude;

  bool _locationLoading = false;
  bool _geocoding = false;
  String? _locationError;
  final _errors = <String, String?>{};
  final _mapController = MapController();

  bool get _isEditing => widget.existing != null;

  bool get _accountHasPhone =>
      (ref.read(currentProfileProvider).value?.phone ?? '').trim().isNotEmpty;

  /// يحرّك الخريطة إلى مركز المحافظة المختارة. لا نضع دبوساً هناك لأن مركز
  /// المحافظة ليس بيت العميل؛ الدبوس يضعه العميل بنفسه (ضغطة أو GPS).
  void _onCityChanged(String? value) {
    final changed = value != _city;
    setState(() {
      _city = value;
      _district = null;
      _region = null;
      // تغيير المحافظة يدوياً يُبطل دبوساً وُضع في محافظة أخرى.
      if (changed) {
        _latitude = null;
        _longitude = null;
      }
    });
    final center = value == null ? null : jordanGovernorateCenters[value];
    if (center != null) {
      _mapController.move(LatLng(center.lat, center.lng), 12);
    }
  }

  /// عند الضغط على الخريطة: نضع النقطة ثم نجلب العنوان التفصيلي ونعبّئه.
  Future<void> _onMapTap(LatLng point) async {
    setState(() {
      _latitude = point.latitude;
      _longitude = point.longitude;
      _geocoding = true;
      _errors['location'] = null;
    });

    final result = await ref
        .read(geocodingServiceProvider)
        .reverse(point.latitude, point.longitude);

    if (!mounted) return;
    setState(() => _geocoding = false);
    if (result == null) return;

    setState(() {
      if (result.governorate != null) {
        _city = result.governorate;
        // نضبط اللواء/المنطقة فقط إن كانا ضمن قوائم هذه المحافظة.
        final districts = jordanPlaces[_city];
        _district = (result.district != null &&
                districts != null &&
                districts.containsKey(result.district))
            ? result.district
            : null;
        final regions =
            _district == null ? null : jordanPlaces[_city]?[_district];
        _region = (result.region != null &&
                regions != null &&
                regions.contains(result.region))
            ? result.region
            : null;
      }
      if (result.street.isNotEmpty && _street.text.trim().isEmpty) {
        _street.text = result.street;
      }
      if (result.landmark.isNotEmpty && _landmark.text.trim().isEmpty) {
        _landmark.text = result.landmark;
      }
    });
    showAppSnack(context, 'تم جلب تفاصيل العنوان من الموقع',
        type: SnackType.success);
  }

  @override
  void initState() {
    super.initState();
    // العنوان الجديد يبدأ من مكان التسجيل، توفيراً للكتابة. ونطابق المكان مع
    // القوائم الرسمية كما في «تعديل البيانات»: الاسم المخزّن قد يختلف كتابةً
    // (مثل «لواء الرمثا») فيظهر اللواء والمنطقة فارغين.
    final profile =
        _isEditing ? null : ref.read(currentProfileProvider).value;
    final place = resolveJordanPlace(
      _city ?? profile?.city,
      _district ?? profile?.district,
      _region ?? profile?.region,
    );
    _city = place.city;
    _district = place.district;
    _region = place.region;
    // عنوان لم يُحفظ يبقى لو خرج العميل أو أُغلق التطبيق (لهذا الحساب فقط).
    initFormDraft(
      namespace: StoreNamespace.addressDraft,
      id: widget.existing?.id ?? 'new',
      base: widget.existing?.toMap() ?? const {},
      controllers: [
        _label,
        _street,
        _building,
        _floor,
        _apartment,
        _landmark,
        _phone,
      ],
    );
  }

  @override
  Map<String, Object?> draftValues() => {
        'label': _label.text,
        'street': _street.text,
        'building': _building.text,
        'floor': _floor.text,
        'apartment': _apartment.text,
        'landmark': _landmark.text,
        'phone': _phone.text,
        'city': _city,
        'district': _district,
        'region': _region,
        'lat': _latitude,
        'lng': _longitude,
      };

  @override
  void applyDraft(Map<String, Object?> v) {
    String str(String k, String fallback) =>
        v[k] is String ? v[k] as String : fallback;
    _label.text = str('label', _label.text);
    _street.text = str('street', _street.text);
    _building.text = str('building', _building.text);
    _floor.text = str('floor', _floor.text);
    _apartment.text = str('apartment', _apartment.text);
    _landmark.text = str('landmark', _landmark.text);
    _phone.text = str('phone', _phone.text);
    _city = v['city'] is String ? v['city'] as String : _city;
    _district = v['district'] is String ? v['district'] as String : null;
    _region = v['region'] is String ? v['region'] as String : null;
    _latitude = v['lat'] is num ? (v['lat'] as num).toDouble() : _latitude;
    _longitude = v['lng'] is num ? (v['lng'] as num).toDouble() : _longitude;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        _mapController.move(_initialCenter, _mapController.camera.zoom);
      } catch (_) {
        // الخريطة لم تُرسم بعد.
      }
    });
  }

  /// مركز الخريطة الأولي: موقع العنوان، وإلا مركز محافظته، وإلا عمّان.
  LatLng get _initialCenter {
    if (_latitude != null && _longitude != null) {
      return LatLng(_latitude!, _longitude!);
    }
    final center = _city == null ? null : jordanGovernorateCenters[_city];
    if (center != null) return LatLng(center.lat, center.lng);
    return const LatLng(31.9539, 35.9106);
  }

  @override
  void dispose() {
    disposeFormDraft();
    for (final controller in [
      _label,
      _street,
      _building,
      _floor,
      _apartment,
      _landmark,
      _phone,
    ]) {
      controller.dispose();
    }
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _useCurrentLocation() async {
    setState(() {
      _locationLoading = true;
      _locationError = null;
    });

    final result =
        await ref.read(locationServiceProvider).requestCurrentPosition();

    if (!mounted) return;
    setState(() => _locationLoading = false);
    switch (result) {
      case LocationGranted(:final latitude, :final longitude):
        final point = LatLng(latitude, longitude);
        _mapController.move(point, 16);
        // نفس مسار الضغط على الخريطة: يضع الدبوس ويعبّئ تفاصيل العنوان.
        await _onMapTap(point);
      case LocationDenied(:final message):
        setState(() => _locationError = message);
    }
  }

  bool _validate() {
    setState(() {
      _errors['label'] =
          _label.text.trim().isEmpty ? 'أدخل اسماً للعنوان.' : null;
      _errors['city'] = _city == null ? 'اختر المحافظة.' : null;
      _errors['district'] = _district == null ? 'اختر اللواء.' : null;
      _errors['region'] = _region == null ? 'اختر المنطقة.' : null;
      _errors['street'] =
          _street.text.trim().isEmpty ? 'أدخل اسم الشارع.' : null;
      // الحساب بلا رقم (دخول بالبريد): رقم العنوان هو الوحيد للتواصل.
      _errors['phone'] = !_accountHasPhone && _phone.text.trim().isEmpty
          ? 'أدخل رقم هاتف ليتواصل معك المندوب.'
          : null;
      // بدون نقطة على الخريطة لا يعرف المندوب أين يوصل.
      _errors['location'] = (_latitude == null || _longitude == null)
          ? 'حدّد موقع البيت على الخريطة: اضغط على مكان البيت أو «استخدم موقعي الحالي».'
          : null;
    });
    return _errors.values.every((error) => error == null);
  }

  Future<void> _submit() async {
    if (!_validate()) {
      // الخطأ قد يكون تحت حقل خارج الشاشة، فلا يظن العميل أن العنوان حُفظ.
      final firstError = _errors.values.whereType<String>().first;
      showAppSnack(
          context,
          _errors['location'] != null
              ? 'حدّد موقع البيت على الخريطة أعلى الصفحة'
              : 'لم يُحفظ العنوان: $firstError',
          type: SnackType.error);
      return;
    }
    FocusScope.of(context).unfocus();

    final address = Address(
      id: widget.existing?.id ?? '',
      label: _label.text.trim(),
      city: _city!,
      district: _district!,
      region: _region!,
      street: _street.text.trim(),
      building: _building.text.trim(),
      floor: _floor.text.trim(),
      apartment: _apartment.text.trim(),
      landmark: _landmark.text.trim(),
      phone: _phone.text.trim(),
      latitude: _latitude,
      longitude: _longitude,
      // أول عنوان يصبح الافتراضي تلقائياً.
      isDefault: widget.existing?.isDefault ??
          (ref.read(addressesProvider).value?.isEmpty ?? true),
    );

    final ok = await ref.read(addressActionProvider.notifier).save(address);
    if (ok) await clearFormDraft();
    if (!mounted) return;
    if (!ok) {
      // الخطأ يظهر أيضاً أسفل النموذج، لكن الزر قد يكون بعيداً عن النظر.
      showAppSnack(context,
          'لم يُحفظ العنوان: ${friendlyError(ref.read(addressActionProvider).error)}',
          type: SnackType.error);
      return;
    }
    showAppSnack(context, 'تم حفظ العنوان', type: SnackType.success);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(addressActionProvider);
    final districts =
        _city == null ? const <String>[] : jordanPlaces[_city]!.keys.toList();
    final regions = _city == null || _district == null
        ? const <String>[]
        : jordanPlaces[_city]![_district] ?? const <String>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'تعديل العنوان' : 'إضافة عنوان جديد'),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          context.pagePadding,
          16,
          context.pagePadding,
          24,
        ),
        children: [
          draftBanner(),
          _LocationCard(
            isLoading: _locationLoading,
            hasLocation: _latitude != null && _longitude != null,
            errorText: _locationError,
            onTap: _useCurrentLocation,
          ),
          SizedBox(height: context.scale(12)),
          // منتقي موقع البيت على الخريطة — وجهة التوصيل الدقيقة.
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 180,
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _initialCenter,
                  initialZoom: _latitude == null ? 12 : 14,
                  onTap: (_, point) => _onMapTap(point),
                ),
                children: [
                  const AppTileLayer(),
                  if (_latitude != null && _longitude != null)
                    MarkerLayer(markers: [
                      Marker(
                        point: LatLng(_latitude!, _longitude!),
                        width: 44,
                        height: 44,
                        alignment: Alignment.topCenter,
                        child: const Icon(Icons.location_on,
                            color: AppColors.navy, size: 40),
                      ),
                    ]),
                  const AppMapAttribution(),
                ],
              ),
            ),
          ),
          SizedBox(height: context.scale(4)),
          Row(
            children: [
              if (_geocoding) ...[
                const SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  _geocoding
                      ? 'جارٍ جلب تفاصيل العنوان من الموقع...'
                      : _errors['location'] != null
                          ? _errors['location']!
                          : _latitude == null
                              ? 'اضغط على مكان بيتك بالخريطة (إلزامي) — يُملأ العنوان تلقائياً.'
                              : 'تم تحديد موقع البيت على الخريطة، وعبّئنا ما أمكن من التفاصيل.',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: _errors['location'] != null
                        ? FontWeight.w700
                        : FontWeight.normal,
                    color: _errors['location'] != null
                        ? AppColors.danger
                        : _latitude == null && !_geocoding
                            ? AppColors.warning
                            : AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: context.scale(20)),
          AuthTextField(
            label: 'اسم العنوان',
            hint: 'مثال: منزل الجدة',
            controller: _label,
            errorText: _errors['label'],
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
                  onChanged: _onCityChanged,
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
          SizedBox(height: context.scale(16)),
          AuthTextField(
            label: 'الشارع',
            hint: 'اسم الشارع',
            controller: _street,
            errorText: _errors['street'],
          ),
          SizedBox(height: context.scale(16)),
          Row(
            children: [
              Expanded(
                child: AuthTextField(
                  label: 'رقم المبنى',
                  controller: _building,
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AuthTextField(
                  label: 'الطابق',
                  controller: _floor,
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AuthTextField(
                  label: 'رقم الشقة',
                  controller: _apartment,
                  keyboardType: TextInputType.number,
                ),
              ),
            ],
          ),
          SizedBox(height: context.scale(16)),
          AuthTextField(
            label: 'علامة مميزة',
            hint: 'مثال: بجانب المسجد أو مقابل الشركة',
            controller: _landmark,
          ),
          SizedBox(height: context.scale(16)),
          AuthTextField(
            label: _accountHasPhone ? 'رقم الهاتف (اختياري)' : 'رقم الهاتف',
            hint: _accountHasPhone
                ? 'رقم بديل للسائق — فارغ = رقم حسابك'
                : '07XXXXXXXX',
            controller: _phone,
            keyboardType: TextInputType.phone,
            errorText: _errors['phone'],
          ),
          if (state.hasError) ...[
            SizedBox(height: context.scale(12)),
            Text(
              friendlyError(state.error),
              style: TextStyle(color: AppColors.danger, fontSize: 13),
            ),
          ],
          SizedBox(height: context.scale(24)),
          ElevatedButton.icon(
            onPressed: state.isLoading ? null : _submit,
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.navy),
            icon: state.isLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.check_circle_outline, size: 18),
            label: Text(_isEditing ? 'حفظ التعديلات' : 'تأكيد العنوان'),
          ),
        ],
      ),
    );
  }
}

class _LocationCard extends StatelessWidget {
  const _LocationCard({
    required this.isLoading,
    required this.hasLocation,
    required this.onTap,
    this.errorText,
  });

  final bool isLoading;
  final bool hasLocation;
  final VoidCallback onTap;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: isLoading ? null : onTap,
          icon: isLoading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  hasLocation ? Icons.check_circle : Icons.my_location,
                  size: 18,
                ),
          label: Text(
            hasLocation ? 'تم تحديد الموقع على الخريطة' : 'استخدم موقعي الحالي',
          ),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            foregroundColor:
                hasLocation ? AppColors.successInk : AppColors.primary,
            side: BorderSide(
              color: hasLocation ? AppColors.successInk : AppColors.primary,
            ),
          ),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              errorText!,
              style: TextStyle(color: AppColors.danger, fontSize: 12),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'الإحداثيات تساعد السائق على الوصول، ولا تغني عن تفاصيل العنوان.',
            style: TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
              height: 1.5,
            ),
          ),
        ),
      ],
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
          initialValue: items.contains(value) ? value : null,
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
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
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
