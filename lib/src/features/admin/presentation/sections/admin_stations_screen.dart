import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/map/app_map_layers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/ui/ds.dart';
import '../../../orders/domain/order.dart';
import '../../../profile/domain/jordan_place_match.dart';
import '../../../profile/presentation/widgets/jordan_place_fields.dart';
import '../../../stations/domain/station.dart';
import '../../application/admin_providers.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_doc.dart';
import '../admin_nav.dart';
import '../widgets/admin_ui.dart';
import 'admin_dashboard_screen.dart';
import 'admin_users_screen.dart';

enum _StationFilter { all, verified, pending, blocked, closed }

/// إدارة كل المحطات: تصفية وبحث، ومنها لتفاصيل كل محطة.
class AdminStationsScreen extends ConsumerStatefulWidget {
  const AdminStationsScreen({super.key});

  @override
  ConsumerState<AdminStationsScreen> createState() =>
      _AdminStationsScreenState();
}

class _AdminStationsScreenState extends ConsumerState<AdminStationsScreen> {
  String _q = '';
  _StationFilter _filter = _StationFilter.all;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(adminStationsProvider);
    final all = async.value ?? const <Station>[];
    final list = all.where((s) {
      final ok = switch (_filter) {
        _StationFilter.all => true,
        _StationFilter.verified => s.isVerified && !s.blocked,
        _StationFilter.pending => !s.isVerified && !s.blocked,
        _StationFilter.blocked => s.blocked,
        _StationFilter.closed => !s.isOpen,
      };
      if (!ok) return false;
      final q = _q.trim();
      return q.isEmpty ||
          s.name.contains(q) ||
          s.fullAddress.contains(q) ||
          s.phone.contains(q);
    }).toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    int count(bool Function(Station) f) => all.where(f).length;

    final repo = ref.read(adminRepositoryProvider)!;

    return AdminPage(
      title: 'المحطات',
      subtitle: '${all.length} محطة مسجّلة',
      body: adminPagedBody<Station>(
        async: async,
        items: list,
        idOf: (s) => s.id,
        resetKey: (_q, _filter),
        onRetry: () => ref.invalidate(adminStationsProvider),
        onRefresh: () async => ref.invalidate(adminStationsProvider),
        header: [
          AdminSearchField(
            hint: 'اسم المحطة، المدينة، أو الهاتف',
            value: _q,
            onChanged: (v) => setState(() => _q = v),
          ),
          const SizedBox(height: 10),
          AdminFilterChips<_StationFilter>(
            options: [
              (_StationFilter.all, 'الكل (${all.length})'),
              (_StationFilter.verified,
                  'موثّقة (${count((s) => s.isVerified && !s.blocked)})'),
              (_StationFilter.pending,
                  'قيد المراجعة (${count((s) => !s.isVerified && !s.blocked)})'),
              (_StationFilter.blocked, 'محظورة (${count((s) => s.blocked)})'),
              (_StationFilter.closed, 'مغلقة الآن'),
            ],
            selected: _filter,
            onSelected: (f) => setState(() => _filter = f),
          ),
          const SizedBox(height: 10),
        ],
        empty: const AdminEmptyLine('لا محطات مطابقة', icon: Icons.water_drop),
        itemBuilder: (_, s) => AdminStationTile(station: s),
        action: adminDeleteAction<Station>(
          repo,
          one: 'المحطة',
          many: 'محطات',
          run: (items) => repo.deleteStations(items.map((s) => s.id)),
          warning: 'تنحذف معها منتجاتها وتقييماتها، وتختفي عن العملاء. '
              'لو بدك توقفها مؤقتاً استخدم «حظر» بدل الحذف.',
        ),
      ),
    );
  }
}

/// تفاصيل محطة للمشرف: الحالة والإجراءات، المالك، الأداء، الطلبات، المنتجات.
class AdminStationDetailScreen extends ConsumerWidget {
  const AdminStationDetailScreen({super.key, required this.stationId});
  final String stationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stations = ref.watch(adminStationsProvider);
    final station = stations.value
        ?.where((s) => s.id == stationId)
        .firstOrNull;
    if (station == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('المحطة')),
        body: stations.isLoading
            ? const Center(child: CircularProgressIndicator())
            : const AdminEmptyLine('المحطة غير موجودة'),
      );
    }

    final doc = ref.watch(adminStationDocsProvider).value?[stationId];
    final owner = station.ownerId.isEmpty
        ? null
        : ref.watch(adminDocProvider('users/${station.ownerId}')).value;
    final orders =
        ref.watch(adminStationOrdersProvider(stationId)).value ?? const <Order>[];
    final products =
        ref.watch(adminSubCollectionProvider('stations/$stationId/products'));
    final repo = ref.read(adminRepositoryProvider);
    final ownerEmail = owner?.str('email') ?? '';
    final rate = doc?.data['commissionRate'] is num
        ? doc!.number('commissionRate')
        : ref.watch(adminCommissionRateProvider);

    final delivered = orders.where((o) => o.status == OrderStatus.delivered);
    final sales = delivered.fold<double>(0, (s, o) => s + o.total);

    Future<void> update(Map<String, dynamic> data, String msg,
            {String? confirm, bool destructive = false}) =>
        runAdminAction(
          context,
          () => repo!.merge('stations/$stationId', data),
          success: msg,
          confirmTitle: confirm,
          confirmMessage: confirm == null ? null : station.name,
          destructive: destructive,
        );

    return AdminPage(
      title: station.name.isEmpty ? 'محطة' : station.name,
      subtitle: station.shortAddress,
      actions: [
        IconButton(
          tooltip: 'تعديل البيانات',
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => pushAdmin(
              context, AdminStationEditScreen(station: station, doc: doc)),
        ),
        IconButton(
          tooltip: 'حذف المحطة نهائياً',
          icon: const Icon(Icons.delete_outline_rounded,
              color: AppColors.danger),
          onPressed: () async {
            final nav = Navigator.of(context);
            final ok = await runAdminAction(
              context,
              () => repo!.deleteStations([stationId]),
              success: 'انحذفت المحطة نهائياً',
              confirmTitle: 'حذف المحطة نهائياً؟',
              confirmMessage: 'رح تنحذف ${station.name} مع منتجاتها '
                  'وتقييماتها من قاعدة البيانات، وما في تراجع. لو بدك '
                  'توقفها مؤقتاً استخدم «حظر» بدل الحذف.',
              confirmLabel: 'حذف نهائي',
              destructive: true,
              confirmIcon: Icons.delete_outline_rounded,
            );
            if (ok) nav.maybePop();
          },
        ),
      ],
      children: [
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  WaterThumb(imageUrl: station.logoUrl, size: 56, radius: 16),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        stationStateBadge(station),
                        StatusBadge(
                          label: station.isOpen ? 'مفتوحة' : 'مغلقة',
                          tone: station.isOpen
                              ? BadgeTone.success
                              : BadgeTone.neutral,
                          dot: true,
                        ),
                        RatingPill(
                            value: station.rating, count: station.ratingCount),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // الإجراءات الثلاثة الأساسية كمفاتيح واضحة الحالة.
              _ToggleRow(
                icon: Icons.verified_rounded,
                title: 'محطة موثّقة',
                subtitle: 'تظهر للعملاء وتستقبل الطلبات',
                value: station.isVerified,
                onChanged: (v) => update(
                  {
                    'isVerified': v,
                    'reviewStatus': v ? 'approved' : 'pending',
                    'reviewedAt': AdminRepository.serverTime,
                  },
                  v ? 'وُثّقت المحطة' : 'أُلغي توثيق المحطة',
                  confirm: v ? null : 'إلغاء توثيق المحطة؟',
                  destructive: !v,
                ),
              ),
              _ToggleRow(
                icon: Icons.storefront_rounded,
                title: 'المتجر مفتوح',
                subtitle: 'يستقبل طلبات جديدة الآن',
                value: station.isOpen,
                onChanged: (v) => update({'isOpen': v},
                    v ? 'فُتح متجر المحطة' : 'أُغلق متجر المحطة'),
              ),
              _ToggleRow(
                icon: Icons.block_rounded,
                title: 'محظورة',
                subtitle: 'تختفي من التطبيق ويُغلق متجرها',
                value: station.blocked,
                danger: true,
                onChanged: (v) => update(
                  v ? {'blocked': true, 'isOpen': false} : {'blocked': false},
                  v ? 'حُظرت المحطة' : 'رُفع الحظر عن المحطة',
                  confirm: v ? 'حظر هذه المحطة؟' : null,
                  destructive: v,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AdminKpiGrid(children: [
          AdminKpi(
              icon: Icons.receipt_long_rounded,
              value: '${orders.length}',
              label: 'كل الطلبات'),
          AdminKpi(
              icon: Icons.payments_rounded,
              value: adminMoney(sales),
              label: 'مبيعات مُسلّمة',
              color: AppColors.success),
          AdminKpi(
              icon: Icons.account_balance_rounded,
              value: adminMoney(sales * rate),
              label: 'العمولة (${(rate * 100).round()}%)',
              color: AppColors.navy),
          AdminKpi(
              icon: Icons.cancel_outlined,
              value:
                  '${orders.where((o) => o.status == OrderStatus.cancelled).length}',
              label: 'طلبات ملغاة',
              color: AppColors.danger),
        ]),
        const SizedBox(height: 12),
        AdminPanel(
          title: 'المالك والتواصل',
          icon: Icons.person_rounded,
          child: Column(
            children: [
              AdminInfoRow('الاسم', owner?.str('fullName', const ['name']) ?? '',
                  onTap: station.ownerId.isEmpty
                      ? null
                      : () => pushAdmin(context,
                          AdminUserDetailScreen(uid: station.ownerId))),
              AdminInfoRow('جوال المحطة', station.phone,
                  ltr: true,
                  onTap: station.phone.isEmpty
                      ? null
                      : () => adminCall(station.phone)),
              AdminInfoRow('جوال المالك', owner?.str('phone') ?? '',
                  ltr: true,
                  onTap: (owner?.str('phone') ?? '').isEmpty
                      ? null
                      : () => adminCall(owner!.str('phone'))),
              AdminInfoRow('البريد', ownerEmail, ltr: true),
              if (ownerEmail.isNotEmpty)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => runAdminAction(
                      context,
                      () => repo!.sendPasswordReset(ownerEmail),
                      success: 'أُرسل رابط تعيين كلمة المرور',
                      confirmTitle: 'إرسال رابط كلمة المرور؟',
                      confirmMessage: ownerEmail,
                      confirmIcon: Icons.key_rounded,
                    ),
                    icon: const Icon(Icons.key_rounded, size: 18),
                    label: const Text('إرسال رابط تعيين كلمة المرور'),
                  ),
                ),
            ],
          ),
        ),
        AdminPanel(
          title: 'بيانات التشغيل',
          icon: Icons.tune_rounded,
          child: Column(
            children: [
              AdminInfoRow(
                  'ساعات العمل',
                  station.hasWorkingHours
                      ? '${station.opensAt} - ${station.closesAt}'
                      : '',
                  ltr: true),
              AdminInfoRow('رسوم التوصيل',
                  station.isFreeDelivery ? 'مجاني' : adminMoney(station.deliveryFee, digits: 2)),
              AdminInfoRow('أقل طلب', '${station.minOrderGallons} قطعة'),
              AdminInfoRow('وقت التوصيل',
                  '${station.etaMinFrom}-${station.etaMinTo} دقيقة'),
              if (station.description.isNotEmpty)
                AdminInfoRow('النبذة', station.description),
            ],
          ),
        ),
        AdminPanel(
          title: 'العنوان والموقع',
          icon: Icons.place_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AdminInfoRow('المحافظة', station.city),
              AdminInfoRow('اللواء', station.district),
              AdminInfoRow('المنطقة', station.region),
              AdminInfoRow('العنوان التفصيلي', station.address),
              AdminInfoRow(
                'الإحداثيات',
                station.hasLocation
                    ? '${station.latitude.toStringAsFixed(5)}, ${station.longitude.toStringAsFixed(5)}'
                    : 'لم يُحدَّد على الخريطة — المحطة لا تظهر للعملاء',
                ltr: station.hasLocation,
                onTap: station.hasLocation
                    ? () => adminOpenUrl(
                        mapLinkFor(station.latitude, station.longitude))
                    : null,
              ),
              if (station.hasLocation) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: AppRadius.control,
                  child: SizedBox(
                    height: 170,
                    child: FlutterMap(
                      options: MapOptions(
                        initialCenter:
                            LatLng(station.latitude, station.longitude),
                        initialZoom: 14,
                        interactionOptions: const InteractionOptions(
                            flags: InteractiveFlag.none),
                      ),
                      children: [
                        const AppTileLayer(),
                        MarkerLayer(markers: [
                          Marker(
                            point: LatLng(station.latitude, station.longitude),
                            width: 40,
                            height: 40,
                            alignment: Alignment.topCenter,
                            child: const Icon(Icons.location_on,
                                color: AppColors.navy, size: 36),
                          ),
                        ]),
                        const AppMapAttribution(),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        AdminPanel(
          title: 'المبيعات (آخر 7 أيام)',
          icon: Icons.insights_rounded,
          child: _Last7(orders: orders),
        ),
        AdminPanel(
          title: 'المنتجات',
          icon: Icons.inventory_2_outlined,
          child: products.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, _) => const Text('تعذّر تحميل المنتجات'),
            data: (list) => list.isEmpty
                ? const Text('لم تُضف منتجات بعد',
                    style: TextStyle(color: AppColors.textSecondary))
                : Column(
                    children: [
                      for (final p in list)
                        AdminInfoRow(
                          '${p.str('name')}${p.flag('published', fallback: true) ? '' : ' (مخفي)'}',
                          adminMoney(p.number('price'), digits: 2),
                        ),
                    ],
                  ),
          ),
        ),
        const SectionHeader(title: 'آخر الطلبات'),
        if (orders.isEmpty)
          const AdminEmptyLine('لا طلبات لهذه المحطة بعد')
        else
          for (final o in orders.take(10))
            AdminOrderTile(order: o, showStation: false),
      ],
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.danger : AppColors.primary;
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            IconSquare(icon, color: color, size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600)),
                  Text(subtitle,
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.textSecondary)),
                ],
              ),
            ),
            Switch(
              value: value,
              onChanged: onChanged,
              activeTrackColor: danger ? AppColors.danger : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _Last7 extends StatelessWidget {
  const _Last7({required this.orders});
  final List<Order> orders;

  @override
  Widget build(BuildContext context) {
    const days = ['إث', 'ثل', 'أر', 'خم', 'جم', 'سب', 'أح'];
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    final values = <double>[];
    final labels = <String>[];
    for (var i = 6; i >= 0; i--) {
      final d = start.subtract(Duration(days: i));
      final next = d.add(const Duration(days: 1));
      values.add(orders
          .where((o) =>
              o.status == OrderStatus.delivered &&
              o.createdAt != null &&
              !o.createdAt!.isBefore(d) &&
              o.createdAt!.isBefore(next))
          .fold<double>(0, (s, o) => s + o.total));
      labels.add(days[d.weekday - 1]);
    }
    return AdminColumnsChart(values: values, labels: labels, showValues: true);
  }
}

/// تعديل بيانات محطة (يكتب في Firestore فينعكس فوراً على الجميع).
class AdminStationEditScreen extends ConsumerStatefulWidget {
  const AdminStationEditScreen({super.key, required this.station, this.doc});
  final Station station;
  final AdminDoc? doc;

  @override
  ConsumerState<AdminStationEditScreen> createState() =>
      _AdminStationEditScreenState();
}

class _AdminStationEditScreenState
    extends ConsumerState<AdminStationEditScreen> {
  late final Map<String, TextEditingController> _c;
  bool _saving = false;

  // المكان من القوائم الرسمية (نفس اختيار العميل وصاحب المحطة).
  String? _city;
  String? _district;
  String? _region;

  @override
  void initState() {
    super.initState();
    final s = widget.station;
    final place = resolveJordanPlace(s.city, s.district, s.region);
    _city = place.city;
    _district = place.district;
    _region = place.region;
    String n(num v) => v == 0 ? '' : '$v';
    final rate = widget.doc?.data['commissionRate'];
    _c = {
      'name': TextEditingController(text: s.name),
      'address': TextEditingController(text: s.address),
      'phone': TextEditingController(text: s.phone),
      'description': TextEditingController(text: s.description),
      'opensAt': TextEditingController(text: s.opensAt),
      'closesAt': TextEditingController(text: s.closesAt),
      'deliveryFee': TextEditingController(text: n(s.deliveryFee)),
      'minOrderGallons': TextEditingController(text: n(s.minOrderGallons)),
      'etaMinFrom': TextEditingController(text: n(s.etaMinFrom)),
      'etaMinTo': TextEditingController(text: n(s.etaMinTo)),
      'lat': TextEditingController(text: n(s.latitude)),
      'lng': TextEditingController(text: n(s.longitude)),
      'logoUrl': TextEditingController(text: s.logoUrl),
      'commission': TextEditingController(
          text: rate is num ? (rate * 100).toStringAsFixed(1) : ''),
    };
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  double _num(String k) => double.tryParse(_c[k]!.text.trim()) ?? 0;

  Future<void> _save() async {
    if (_c['name']!.text.trim().isEmpty) return;
    final data = <String, dynamic>{
      'name': _c['name']!.text.trim(),
      // ما لم يُختر من القوائم يبقى كما هو (لا نمسح بيانات قديمة).
      if (_city != null) 'city': _city,
      if (_district != null) 'district': _district,
      if (_region != null) 'region': _region,
      'address': _c['address']!.text.trim(),
      'phone': _c['phone']!.text.trim(),
      'description': _c['description']!.text.trim(),
      'opensAt': _c['opensAt']!.text.trim(),
      'closesAt': _c['closesAt']!.text.trim(),
      'deliveryFee': _num('deliveryFee'),
      'minOrderGallons': _num('minOrderGallons').round(),
      'etaMinFrom': _num('etaMinFrom').round(),
      'etaMinTo': _num('etaMinTo').round(),
      'logoUrl': _c['logoUrl']!.text.trim(),
    };
    // لا نكتب الموقع إلا إذا كان صالحاً كي لا نُخفي المحطة بالخطأ.
    final lat = _num('lat'), lng = _num('lng');
    if (lat != 0 && lng != 0) data['location'] = {'lat': lat, 'lng': lng};
    final rateText = _c['commission']!.text.trim();
    if (rateText.isNotEmpty) data['commissionRate'] = _num('commission') / 100;

    setState(() => _saving = true);
    final ok = await runAdminAction(
      context,
      () => ref
          .read(adminRepositoryProvider)!
          .merge('stations/${widget.station.id}', data),
      success: 'حُفظت بيانات المحطة',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  Widget _field(String key, String label,
      {TextInputType? type, int lines = 1, String? hint, bool ltr = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: _c[key],
        keyboardType: type,
        minLines: 1,
        maxLines: lines,
        textDirection: ltr ? TextDirection.ltr : null,
        inputFormatters: type == TextInputType.number
            ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-]'))]
            : null,
        decoration: InputDecoration(labelText: label, hintText: hint),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const num = TextInputType.number;
    return AdminPage(
      title: 'تعديل المحطة',
      subtitle: widget.station.name,
      bottom: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: ElevatedButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.4, color: Colors.white))
              : const Text('حفظ التعديلات'),
        ),
      ),
      children: [
        AdminPanel(
          title: 'البيانات الأساسية',
          child: Column(children: [
            _field('name', 'اسم المحطة'),
            _field('phone', 'رقم الجوال',
                type: TextInputType.phone, ltr: true, hint: '+9627...'),
            _field('description', 'نبذة تعريفية', lines: 3),
            _field('logoUrl', 'رابط الشعار (اختياري)',
                type: TextInputType.url, ltr: true),
          ]),
        ),
        AdminPanel(
          title: 'التشغيل والتوصيل',
          child: Column(children: [
            Row(children: [
              Expanded(child: _field('opensAt', 'يفتح', hint: '08:00', ltr: true)),
              const SizedBox(width: 10),
              Expanded(child: _field('closesAt', 'يغلق', hint: '22:00', ltr: true)),
            ]),
            Row(children: [
              Expanded(child: _field('deliveryFee', 'رسوم التوصيل', type: num)),
              const SizedBox(width: 10),
              Expanded(child: _field('minOrderGallons', 'أقل طلب', type: num)),
            ]),
            Row(children: [
              Expanded(child: _field('etaMinFrom', 'التوصيل من (د)', type: num)),
              const SizedBox(width: 10),
              Expanded(child: _field('etaMinTo', 'إلى (د)', type: num)),
            ]),
          ]),
        ),
        AdminPanel(
          title: 'العنوان والموقع',
          child: Column(children: [
            JordanPlaceFields(
              city: _city,
              district: _district,
              region: _region,
              onChanged: (c, d, r) => setState(() {
                _city = c;
                _district = d;
                _region = r;
              }),
            ),
            const SizedBox(height: 12),
            _field('address', 'العنوان التفصيلي',
                lines: 2, hint: 'الشارع، رقم المبنى، علامة مميزة'),
            _PinPicker(
              lat: _num('lat'),
              lng: _num('lng'),
              onPick: (lat, lng) => setState(() {
                _c['lat']!.text = lat.toStringAsFixed(6);
                _c['lng']!.text = lng.toStringAsFixed(6);
              }),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _field('lat', 'خط العرض', type: num, ltr: true)),
              const SizedBox(width: 10),
              Expanded(child: _field('lng', 'خط الطول', type: num, ltr: true)),
            ]),
          ]),
        ),
        AdminPanel(
          title: 'العمولة',
          child: Column(children: [
            _field('commission', 'نسبة عمولة خاصة بالمحطة (%)',
                type: num,
                hint: 'فارغ = النسبة الافتراضية للمنصّة'),
          ]),
        ),
      ],
    );
  }
}

/// خريطة صغيرة يضع المشرف عليها موقع المحطة بلمسة.
class _PinPicker extends StatelessWidget {
  const _PinPicker({required this.lat, required this.lng, required this.onPick});
  final double lat;
  final double lng;
  final void Function(double lat, double lng) onPick;

  @override
  Widget build(BuildContext context) {
    final has = lat != 0 && lng != 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: AppRadius.control,
          child: SizedBox(
            height: 190,
            child: FlutterMap(
              options: MapOptions(
                initialCenter: has ? LatLng(lat, lng) : const LatLng(31.95, 35.91),
                initialZoom: has ? 15 : 8,
                onTap: (_, p) => onPick(p.latitude, p.longitude),
              ),
              children: [
                const AppTileLayer(),
                if (has)
                  MarkerLayer(markers: [
                    Marker(
                      point: LatLng(lat, lng),
                      width: 40,
                      height: 40,
                      alignment: Alignment.topCenter,
                      child: const Icon(Icons.location_on,
                          color: AppColors.navy, size: 36),
                    ),
                  ]),
                const AppMapAttribution(),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        const Text('اضغط على الخريطة لتغيير موقع المحطة.',
            style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
      ],
    );
  }
}
