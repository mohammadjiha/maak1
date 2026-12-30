import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/map/app_map_layers.dart';
import '../../../core/location/location_service.dart';
import '../../../core/storage/image_upload_field.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../../addresses/data/geocoding_service.dart';
import '../domain/order_limits.dart';
import '../../auth/application/auth_providers.dart';
import '../../profile/domain/jordan_place_match.dart';
import '../../profile/domain/jordan_places.dart';
import '../../profile/presentation/widgets/jordan_place_fields.dart';
import '../application/station_owner_providers.dart';
import '../domain/station.dart';
import '../../../core/persistence/screen_journal.dart';
import '../../../core/persistence/form_draft.dart';
import '../../../core/persistence/local_store.dart';

/// نموذج إجباري يملأ فيه صاحب المحطة البيانات التي تظهر للعميل.
class StationInfoFormScreen extends ConsumerStatefulWidget {
  const StationInfoFormScreen({super.key, required this.station});

  final Station station;

  @override
  ConsumerState<StationInfoFormScreen> createState() =>
      _StationInfoFormScreenState();
}

class _StationInfoFormScreenState
    extends ConsumerState<StationInfoFormScreen>
    with FormDraftMixin<StationInfoFormScreen> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _address;

  // المكان من القوائم الرسمية (نفس اختيار العميل) بدل الكتابة الحرّة.
  String? _city;
  String? _district;
  String? _region;
  bool _geocoding = false;
  final _errors = <String, String?>{};
  late final TextEditingController _phone;
  late final TextEditingController _deliveryFee;
  late final TextEditingController _minOrder;
  late final TextEditingController _maxUnits;
  late final TextEditingController _minSubtotal;
  late final TextEditingController _maxSubtotal;

  /// رقم آخر طلب «عنوان من الموقع»: ردّ متأخر لنقطة سابقة لا يكتب فوق
  /// عنوان النقطة المختارة الآن.
  int _geocodeSeq = 0;
  late final TextEditingController _etaFrom;
  late final TextEditingController _etaTo;

  late String _opensAt;
  late String _closesAt;
  late bool _isOpen;

  final _mapController = MapController();
  late double _lat;
  late double _lng;
  bool _locatingMe = false;

  late String _coverUrl;
  late String _logoUrl;
  String _licenseUrl = '';
  String _idUrl = '';

  bool get _hasLocation => _lat != 0 && _lng != 0;

  @override
  void initState() {
    super.initState();
    final s = widget.station;
    _lat = s.latitude;
    _lng = s.longitude;
    _name = TextEditingController(text: s.name);
    _description = TextEditingController(text: s.description);
    _coverUrl = s.imageUrl;
    _logoUrl = s.logoUrl;
    // بيانات قديمة مكتوبة يدوياً تُطابَق مع القوائم إن أمكن.
    final place = resolveJordanPlace(s.city, s.district, s.region);
    _city = place.city;
    _district = place.district;
    _region = place.region;
    _address = TextEditingController(text: s.address);
    _phone = TextEditingController(text: s.phone);
    _deliveryFee = TextEditingController(
        text: s.deliveryFee == 0 ? '' : s.deliveryFee.toStringAsFixed(2));
    _minOrder = TextEditingController(
        text: s.minOrderGallons == 0 ? '' : '${s.minOrderGallons}');
    _maxUnits = TextEditingController(
        text: s.maxOrderUnits == 0 ? '' : '${s.maxOrderUnits}');
    _minSubtotal = TextEditingController(
        text: s.minOrderSubtotal == 0
            ? ''
            : s.minOrderSubtotal.toStringAsFixed(2));
    _maxSubtotal = TextEditingController(
        text: s.maxOrderSubtotal == 0
            ? ''
            : s.maxOrderSubtotal.toStringAsFixed(2));
    _etaFrom =
        TextEditingController(text: s.etaMinFrom == 0 ? '' : '${s.etaMinFrom}');
    _etaTo = TextEditingController(text: s.etaMinTo == 0 ? '' : '${s.etaMinTo}');
    _opensAt = s.opensAt;
    _closesAt = s.closesAt;
    _isOpen = s.isOpen;
    // تعديلات لم تُحفظ تبقى لو أُغلق التطبيق، ولا تُطبَّق على المحطة إلا
    // بزر الحفظ. الأصل للمقارنة: بيانات المحطة لحظة فتح النموذج.
    initFormDraft(
      namespace: StoreNamespace.stationDraft,
      id: s.id.isEmpty ? 'new' : s.id,
      base: _baseOf(s),
      controllers: [
        _name,
        _description,
        _address,
        _phone,
        _deliveryFee,
        _minOrder,
        _maxUnits,
        _minSubtotal,
        _maxSubtotal,
        _etaFrom,
        _etaTo,
      ],
    );
  }

  static Map<String, Object?> _baseOf(Station s) => {
        'name': s.name,
        'description': s.description,
        'address': s.address,
        'city': s.city,
        'district': s.district,
        'region': s.region,
        'phone': s.phone,
        'deliveryFee': s.deliveryFee,
        'minOrder': s.minOrderGallons,
        'maxUnits': s.maxOrderUnits,
        'minSubtotal': s.minOrderSubtotal,
        'maxSubtotal': s.maxOrderSubtotal,
        'etaFrom': s.etaMinFrom,
        'etaTo': s.etaMinTo,
        'opensAt': s.opensAt,
        'closesAt': s.closesAt,
        'isOpen': s.isOpen,
        'lat': s.latitude,
        'lng': s.longitude,
        'cover': s.imageUrl,
        'logo': s.logoUrl,
      };

  /// صور الهوية والترخيص لا تدخل المسودة عمداً: مستندات خاصة لا تُترك على
  /// الجهاز، ويُطلب رفعها من جديد إن لم تُحفظ.
  @override
  Map<String, Object?> draftValues() => {
        'name': _name.text,
        'description': _description.text,
        'address': _address.text,
        'city': _city,
        'district': _district,
        'region': _region,
        'phone': _phone.text,
        'deliveryFee': _deliveryFee.text,
        'minOrder': _minOrder.text,
        'maxUnits': _maxUnits.text,
        'minSubtotal': _minSubtotal.text,
        'maxSubtotal': _maxSubtotal.text,
        'etaFrom': _etaFrom.text,
        'etaTo': _etaTo.text,
        'opensAt': _opensAt,
        'closesAt': _closesAt,
        'isOpen': _isOpen,
        'lat': _lat,
        'lng': _lng,
        'cover': _coverUrl,
        'logo': _logoUrl,
      };

  @override
  void applyDraft(Map<String, Object?> v) {
    String str(String k, String fallback) =>
        v[k] is String ? v[k] as String : fallback;
    _name.text = str('name', _name.text);
    _description.text = str('description', _description.text);
    _address.text = str('address', _address.text);
    _city = v['city'] is String ? v['city'] as String : _city;
    _district = v['district'] is String ? v['district'] as String : _district;
    _region = v['region'] is String ? v['region'] as String : _region;
    _phone.text = str('phone', _phone.text);
    _deliveryFee.text = str('deliveryFee', _deliveryFee.text);
    _minOrder.text = str('minOrder', _minOrder.text);
    _maxUnits.text = str('maxUnits', _maxUnits.text);
    _minSubtotal.text = str('minSubtotal', _minSubtotal.text);
    _maxSubtotal.text = str('maxSubtotal', _maxSubtotal.text);
    _etaFrom.text = str('etaFrom', _etaFrom.text);
    _etaTo.text = str('etaTo', _etaTo.text);
    _opensAt = str('opensAt', _opensAt);
    _closesAt = str('closesAt', _closesAt);
    if (v['isOpen'] is bool) _isOpen = v['isOpen'] as bool;
    if (v['lat'] is num) _lat = (v['lat'] as num).toDouble();
    if (v['lng'] is num) _lng = (v['lng'] as num).toDouble();
    _coverUrl = str('cover', _coverUrl);
    _logoUrl = str('logo', _logoUrl);
    if (_hasLocation) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          _mapController.move(LatLng(_lat, _lng), _mapController.camera.zoom);
        } catch (_) {
          // الخريطة لم تُرسم بعد: تبدأ من الموقع المستعاد على أي حال.
        }
      });
    }
  }

  @override
  void dispose() {
    disposeFormDraft();
    for (final c in [
      _name,
      _description,
      _address,
      _phone,
      _deliveryFee,
      _minOrder,
      _maxUnits,
      _minSubtotal,
      _maxSubtotal,
      _etaFrom,
      _etaTo,
    ]) {
      c.dispose();
    }
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // شاشة قابلة للاستعادة عند فتح التطبيق من جديد (معرّفات فقط).
    return TrackedScreen(
      role: JournalRole.owner,
      screen: const ScreenRef(ScreenKind.ownerStationForm),
      child: _buildScreen(context),
    );
  }

  Widget _buildScreen(BuildContext context) {
    final busy = ref.watch(saveStationInfoProvider).isLoading;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        iconTheme: const IconThemeData(color: AppColors.navy),
        title: const Text('بيانات المحطة',
            style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: AppColors.navy)),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          draftBanner(),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'هذه البيانات تظهر للعميل عند فتح محطتك. الحقول المعلّمة بـ * إلزامية.',
              style: TextStyle(color: AppColors.primaryDark, fontSize: 12),
            ),
          ),
          const SizedBox(height: 16),
          _label('اسم المحطة *'),
          _field(_name, hint: 'مثال: محطة نبع النقاء'),
          const SizedBox(height: 12),
          _label('نبذة تعريفية'),
          _field(_description, hint: 'وصف مختصر للمحطة...', lines: 2),
          const SizedBox(height: 12),
          _label('موقع المحطة على الخريطة *'),
          _locationPicker(),
          const SizedBox(height: 4),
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
                      ? 'جارٍ جلب العنوان من الموقع...'
                      : _hasLocation
                          ? 'الإحداثيات: ${_lat.toStringAsFixed(5)}، ${_lng.toStringAsFixed(5)}'
                          : 'اضغط على مكان المحطة بالخريطة — يُعبّأ العنوان تلقائياً، وهذا الموقع هو ما يظهر للعميل ويُحسب منه القرب.',
                  style: TextStyle(
                      color: _hasLocation || _geocoding
                          ? AppColors.textSecondary
                          : AppColors.warning,
                      fontSize: 10.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          JordanPlaceFields(
            city: _city,
            district: _district,
            region: _region,
            cityError: _errors['city'],
            districtError: _errors['district'],
            regionError: _errors['region'],
            onChanged: (c, d, r) => setState(() {
              _city = c;
              _district = d;
              _region = r;
              _errors.clear();
            }),
          ),
          const SizedBox(height: 12),
          _label('العنوان التفصيلي'),
          _field(_address,
              hint: 'الشارع، رقم المبنى، علامة مميزة (مثال: شارع الجامعة، بجانب المسجد)',
              lines: 2),
          const SizedBox(height: 12),
          _label('رقم الهاتف *'),
          _field(_phone, hint: '07XXXXXXXX', number: true),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _timeField('يفتح *', _opensAt, (t) {
                setState(() => _opensAt = t);
              })),
              const SizedBox(width: 12),
              Expanded(child: _timeField('يغلق *', _closesAt, (t) {
                setState(() => _closesAt = t);
              })),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label('رسوم التوصيل'),
                    _field(_deliveryFee,
                        hint: '0 = مجاني', suffix: 'د.أ', number: true),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label('أقل عدد وحدات للطلب'),
                    _field(_minOrder, hint: 'بلا حد', number: true),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _label('حدود الطلب (اختيارية)'),
          const Text(
            'الوحدة = وحدة البيع كما في منتجاتك (جالون، كرتونة...). القيمة '
            'تُحسب على المنتجات فقط قبل رسوم التوصيل. اتركها فارغة بلا حد. '
            'تظهر هذه الشروط للعميل قبل إتمام الطلب، ويفرضها الخادم أيضاً.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label('أقصى عدد وحدات'),
                    _field(_maxUnits, hint: 'بلا حد', number: true),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label('أقل قيمة منتجات'),
                    _field(_minSubtotal,
                        hint: 'بلا حد', suffix: 'د.أ', number: true),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label('أقصى قيمة منتجات'),
                    _field(_maxSubtotal,
                        hint: 'بلا حد', suffix: 'د.أ', number: true),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _label('مدة التوصيل المتوقعة (دقيقة) *'),
          Row(
            children: [
              Expanded(child: _field(_etaFrom, hint: 'من', number: true)),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('-'),
              ),
              Expanded(child: _field(_etaTo, hint: 'إلى', number: true)),
            ],
          ),
          const SizedBox(height: 12),
          _label('صورة واجهة المحطة'),
          ImageUploadField(
            key: ValueKey('cover:$_coverUrl'),
            initialUrl: _coverUrl,
            folder: 'stations/${widget.station.id}',
            placeholder: 'إضافة صورة الواجهة',
            onChanged: (url) => setState(() => _coverUrl = url),
          ),
          const SizedBox(height: 12),
          _label('شعار المحطة'),
          ImageUploadField(
            key: ValueKey('logo:$_logoUrl'),
            initialUrl: _logoUrl,
            folder: 'stations/${widget.station.id}',
            placeholder: 'شعار',
            height: 90,
            circle: true,
            onChanged: (url) => setState(() => _logoUrl = url),
          ),
          const SizedBox(height: 16),
          _label('مستندات التوثيق (تُراجَع من الإدارة)'),
          const SizedBox(height: 6),
          _label('صورة الهوية / السجل التجاري'),
          ImageUploadField(
            initialUrl: _idUrl,
            folder: 'stations/${widget.station.id}/kyc',
            placeholder: 'إرفاق صورة الهوية',
            onChanged: (url) => _idUrl = url,
          ),
          const SizedBox(height: 12),
          _label('ترخيص البلدية / رخصة المهنة'),
          ImageUploadField(
            initialUrl: _licenseUrl,
            folder: 'stations/${widget.station.id}/kyc',
            placeholder: 'إرفاق صورة الترخيص',
            onChanged: (url) => _licenseUrl = url,
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Switch(
                    value: _isOpen,
                    onChanged: (v) => setState(() => _isOpen = v)),
                const Spacer(),
                Text(_isOpen ? 'المحطة مفتوحة الآن' : 'المحطة مغلقة',
                    style: const TextStyle(
                        color: AppColors.navy,
                        fontWeight: FontWeight.bold,
                        fontSize: 13)),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: SizedBox(
          height: 50,
          child: ElevatedButton(
            onPressed: busy ? null : _save,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryDark,
              elevation: 0,
              shape:
                  RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Text('حفظ ونشر البيانات',
                    style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15)),
          ),
        ),
      ),
    );
  }

  // ــــــــــ مكوّنات ــــــــــ

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Align(
          alignment: Alignment.centerRight,
          child: Text(text,
              style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 12,
                  fontWeight: FontWeight.bold)),
        ),
      );

  Widget _field(TextEditingController controller,
      {String? hint, String? suffix, bool number = false, int lines = 1}) {
    return TextField(
      controller: controller,
      textAlign: TextAlign.right,
      maxLines: lines,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      inputFormatters: number
          ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))]
          : null,
      decoration: InputDecoration(
        hintText: hint,
        suffixText: suffix,
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary),
        ),
      ),
    );
  }

  Widget _locationPicker() {
    final center = LatLng(_hasLocation ? _lat : 31.9539,
        _hasLocation ? _lng : 35.9106);
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 200,
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: center,
                initialZoom: 14,
                onTap: (_, point) => _setLocation(point),
              ),
              children: [
                const AppTileLayer(),
                if (_hasLocation)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: LatLng(_lat, _lng),
                        width: 44,
                        height: 44,
                        alignment: Alignment.topCenter,
                        child: const Icon(Icons.location_on,
                            color: AppColors.navy, size: 40),
                      ),
                    ],
                  ),
                const AppMapAttribution(),
              ],
            ),
            Positioned(
              top: 8,
              left: 8,
              child: FloatingActionButton.small(
                heroTag: 'locateMeStation',
                backgroundColor: Colors.white,
                foregroundColor: AppColors.primary,
                onPressed: _locatingMe ? null : _useMyLocation,
                child: _locatingMe
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.my_location),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _useMyLocation() async {
    setState(() => _locatingMe = true);
    final result =
        await ref.read(locationServiceProvider).requestCurrentPosition();
    if (!mounted) return;
    setState(() => _locatingMe = false);
    switch (result) {
      case LocationGranted(:final latitude, :final longitude):
        _mapController.move(LatLng(latitude, longitude), 15);
        await _setLocation(LatLng(latitude, longitude));
      case LocationDenied(:final message):
        _snack(message);
    }
  }

  /// يضع دبوس المحطة ثم يجلب العنوان من الموقع ويعبّئ ما يطابق القوائم
  /// (نفس سلوك عنوان العميل)، دون أن يمسح ما كتبه صاحب المحطة.
  Future<void> _setLocation(LatLng point) async {
    final seq = ++_geocodeSeq;
    setState(() {
      _lat = point.latitude;
      _lng = point.longitude;
      _geocoding = true;
    });
    final result = await ref
        .read(geocodingServiceProvider)
        .reverse(point.latitude, point.longitude);
    // اختار صاحب المحطة نقطة أخرى قبل وصول هذا الرد: نتجاهله، فلا تُكتب
    // محافظة/منطقة النقطة القديمة على الموقع الجديد.
    if (!mounted || seq != _geocodeSeq) return;
    setState(() {
      _geocoding = false;
      if (result == null) return;
      final gov = result.governorate;
      if (gov != null && jordanPlaces.containsKey(gov)) {
        _city = gov;
        final districts = jordanPlaces[gov]!;
        _district =
            districts.containsKey(result.district) ? result.district : null;
        final regions = _district == null ? null : districts[_district];
        _region = regions != null && regions.contains(result.region)
            ? result.region
            : null;
        _errors.clear();
      }
      if (_address.text.trim().isEmpty) {
        _address.text = joinPlaceParts([result.street, result.landmark]);
      }
    });
  }

  Widget _timeField(String label, String value, ValueChanged<String> onPick) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _label(label),
        InkWell(
          onTap: () async {
            final now = TimeOfDay.now();
            final picked = await showTimePicker(
              context: context,
              initialTime: _parse(value) ?? now,
            );
            if (picked != null) {
              final h = picked.hour.toString().padLeft(2, '0');
              final m = picked.minute.toString().padLeft(2, '0');
              onPick('$h:$m');
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.access_time,
                    size: 18, color: AppColors.primary),
                const Spacer(),
                Text(value.isEmpty ? 'اختر الوقت' : value,
                    style: TextStyle(
                        color: value.isEmpty ? AppColors.textSecondary : AppColors.navy,
                        fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  TimeOfDay? _parse(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return TimeOfDay(hour: h, minute: m);
  }

  Future<void> _save() async {
    final missing = <String>[];
    setState(() {
      _errors['city'] = _city == null ? 'اختر المحافظة.' : null;
      _errors['district'] = _district == null ? 'اختر اللواء.' : null;
      _errors['region'] = _region == null ? 'اختر المنطقة.' : null;
    });
    if (_name.text.trim().isEmpty) missing.add('اسم المحطة');
    if (_city == null) missing.add('المحافظة');
    if (_district == null) missing.add('اللواء');
    if (_region == null) missing.add('المنطقة');
    if (_phone.text.trim().isEmpty) missing.add('رقم الهاتف');
    if (_opensAt.isEmpty || _closesAt.isEmpty) missing.add('ساعات العمل');
    if (!_hasLocation) missing.add('موقع المحطة على الخريطة');
    final limits = _readLimits();
    if (limits.error != null) {
      _snack(limits.error!);
      return;
    }
    final etaFrom = int.tryParse(_etaFrom.text.trim()) ?? 0;
    final etaTo = int.tryParse(_etaTo.text.trim()) ?? 0;
    if (etaFrom <= 0 || etaTo <= 0) missing.add('مدة التوصيل');

    if (missing.isNotEmpty) {
      _snack('أكمل الحقول الإلزامية: ${missing.join('، ')}');
      return;
    }

    final updated = widget.station.copyWith(
      name: _name.text.trim(),
      description: _description.text.trim(),
      imageUrl: _coverUrl,
      logoUrl: _logoUrl,
      city: _city,
      district: _district,
      region: _region,
      address: _address.text.trim(),
      latitude: _lat,
      longitude: _lng,
      phone: _phone.text.trim(),
      deliveryFee: double.tryParse(_deliveryFee.text.trim()) ?? 0,
      minOrderGallons: limits.minUnits,
      maxOrderUnits: limits.maxUnits,
      minOrderSubtotal: limits.minSubtotal,
      maxOrderSubtotal: limits.maxSubtotal,
      etaMinFrom: etaFrom,
      etaMinTo: etaTo,
      opensAt: _opensAt,
      closesAt: _closesAt,
      isOpen: _isOpen,
    );

    final ok = await ref.read(saveStationInfoProvider.notifier).save(updated);
    if (ok) await clearFormDraft();

    // مستندات التوثيق (صورة الهوية والترخيص) تُكتب في وثيقة خاصة
    // stations/{id}/private/kyc لا يقرأها إلا صاحب المحطة والمشرف، لا على
    // وثيقة المحطة التي يقرأها كل المستخدمين. نكتب المرفوع فقط كي لا نمحو السابق.
    final kyc = <String, dynamic>{
      if (_idUrl.isNotEmpty) 'idImageUrl': _idUrl,
      if (_licenseUrl.isNotEmpty) 'licensePdfUrl': _licenseUrl,
    };
    if (ok && kyc.isNotEmpty && ref.read(firebaseReadyProvider)) {
      try {
        await FirebaseFirestore.instance
            .collection('stations')
            .doc(widget.station.id)
            .collection('private')
            .doc('kyc')
            .set(kyc, SetOptions(merge: true));
      } catch (_) {}
    }

    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      _snack('تم حفظ بيانات المحطة، صارت ظاهرة للعملاء');
    } else {
      _snack('تعذّر الحفظ، حاول مجدداً');
    }
  }

  /// يقرأ حدود الطلب ويتحقق منها بنفس حدود الخادم (القواعد ترفض غيرها).
  ({
    int minUnits,
    int maxUnits,
    double minSubtotal,
    double maxSubtotal,
    String? error,
  }) _readLimits() {
    int? units(TextEditingController c) {
      final t = c.text.trim();
      if (t.isEmpty) return 0;
      return int.tryParse(t);
    }

    double? money(TextEditingController c) {
      final t = c.text.trim();
      if (t.isEmpty) return 0;
      return double.tryParse(t);
    }

    final minUnits = units(_minOrder);
    final maxUnits = units(_maxUnits);
    final minSub = money(_minSubtotal);
    final maxSub = money(_maxSubtotal);
    String? error;
    if (minUnits == null || maxUnits == null) {
      error = 'عدد الوحدات رقم صحيح بلا كسور.';
    } else if (minSub == null || maxSub == null) {
      error = 'أدخل قيمة الطلب بالدينار بشكل صحيح (مثل 4.50).';
    } else if (minUnits > 500) {
      error = 'أقل عدد وحدات لا يتجاوز 500.';
    } else if (maxUnits > kMaxStationUnitsLimit) {
      error = 'أقصى عدد وحدات لا يتجاوز $kMaxStationUnitsLimit.';
    } else if (maxUnits > 0 && maxUnits < minUnits) {
      error = 'أقصى عدد وحدات أقل من أقل عدد وحدات.';
    } else if (minSub > 1000) {
      error = 'أقل قيمة منتجات لا تتجاوز 1000 د.أ.';
    } else if (maxSub > kMaxStationSubtotalLimit) {
      error = 'أقصى قيمة منتجات لا تتجاوز '
          '${kMaxStationSubtotalLimit.toStringAsFixed(0)} د.أ.';
    } else if (maxSub > 0 && maxSub < minSub) {
      error = 'أقصى قيمة منتجات أقل من أقل قيمة.';
    }
    return (
      minUnits: minUnits ?? 0,
      maxUnits: maxUnits ?? 0,
      minSubtotal: minSub ?? 0,
      maxSubtotal: maxSub ?? 0,
      error: error,
    );
  }

  void _snack(String message) {
    showAppSnack(context, message);
  }
}
