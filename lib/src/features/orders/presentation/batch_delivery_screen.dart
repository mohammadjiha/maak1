import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/map/app_map_layers.dart';
import '../../../core/device/device_id.dart';
import '../../../core/location/location_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../../drivers/application/driver_providers.dart';
import '../application/live_location.dart';
import '../application/order_providers.dart';
import '../data/order_repository.dart';
import '../domain/order.dart';

/// جولة توصيل مجمّعة: مندوب واحد يوصّل عدة طلبات في رحلة واحدة.
/// يبثّ موقع الجهاز مرة واحدة ويكتبه إلى كل طلبات الجولة النشطة، فيرى كل عميل
/// نفس المركبة تتحرّك على خريطة طلبه هو فقط. الترتيب يدوي بيد المندوب.
class BatchDeliveryScreen extends ConsumerStatefulWidget {
  const BatchDeliveryScreen({super.key, required this.orderIds});

  /// معرّفات طلبات الجولة بالترتيب الذي اختاره المندوب.
  final List<String> orderIds;

  @override
  ConsumerState<BatchDeliveryScreen> createState() =>
      _BatchDeliveryScreenState();
}

class _BatchDeliveryScreenState extends ConsumerState<BatchDeliveryScreen> {
  final _map = MapController();
  StreamSubscription<Position>? _sub;
  final _throttle = LiveLocationThrottle();
  LatLng? _myPos;
  bool _sharing = false;
  bool _started = false;

  late List<String> _ids; // الترتيب اليدوي الحيّ.
  final Set<String> _locked = {}; // الطلبات المحجوزة لهذا الجهاز.

  /// نبض دوري يُبقي حجز كل طلبات الجولة حيّاً ولو توقّف المندوب.
  Timer? _heartbeat;

  /// آخر «عدد توصيلات قبلك» كُتب لكل طلب — لا نكتب إلا عند التغيّر.
  final Map<String, int> _sentPositions = {};

  /// طلبات نبّهنا المندوب بالاقتراب منها (مرة لكل طلب).
  final Set<String> _nearNotified = {};

  static const _nearKm = 0.15;

  /// أُغلقت الشاشة أو بدأ إنهاؤها — لا نكرّر الإغلاق من إطارات لاحقة.
  bool _ending = false;

  // يُحفظان عند الفتح: `ref` لا يجوز استعماله داخل dispose (يرمي استثناءً
  // فتبقى طلبات الجولة محجوزة ولا تُغلق الخريطة).
  late final OrderRepository _repo = ref.read(orderRepositoryProvider);
  late final String _deviceId = ref.read(deviceIdProvider);

  @override
  void initState() {
    super.initState();
    _repo;
    _deviceId;
    _ids = [...widget.orderIds];
    WidgetsBinding.instance.addPostFrameCallback((_) => _startTrip());
  }

  @override
  void dispose() {
    _heartbeat?.cancel();
    _sub?.cancel();
    _resetPositions();
    _releaseAll();
    _map.dispose();
    super.dispose();
  }

  List<Order> _liveOrders([List<Order>? all]) {
    all ??= ref.read(deliveryOrdersProvider).value ?? const <Order>[];
    final byId = {for (final o in all) o.id: o};
    return [
      for (final id in _ids)
        if (byId[id] != null) byId[id]!
    ];
  }

  /// حجز كل الطلبات، وإخراج الجاهزة منها للتوصيل، ثم بدء بثّ الموقع.
  Future<void> _startTrip() async {
    final actions = ref.read(orderActionsProvider.notifier);

    // نستبعد ما لا نستطيع حجزه (يوصّله مندوب آخر من جهازه) أو ما تغيّرت
    // حالته منذ فُتحت الجولة (أُلغي/أُخرج من جهاز آخر)، فلا نُخرجه ولا نعرض
    // عليه زر «وصلت».
    var skipped = 0;
    for (final o in _liveOrders()) {
      if (!mounted) break; // خرج المندوب أثناء البدء: لا نُخرج بقية الطلبات.
      final ok = (o.status == OrderStatus.ready ||
              o.status == OrderStatus.onTheWay) &&
          !o.lockedByOther(_deviceId) &&
          await _repo.claimDelivery(o.id, _deviceId);
      if (!ok) {
        skipped++;
        continue;
      }
      _locked.add(o.id);
      // الجاهز يُخرج للتوصيل (في الطريق)؛ إن سبقنا أحد إليه نتركه.
      if (o.status == OrderStatus.ready && !await actions.dispatch(o.id)) {
        _locked.remove(o.id);
        await _repo.releaseDelivery(o.id, _deviceId);
        skipped++;
      }
    }
    if (!mounted) {
      _releaseAll(); // حجوزات تمّت بعد إغلاق الشاشة.
      return;
    }
    setState(() {
      _ids.removeWhere((id) => !_locked.contains(id));
      _started = true;
    });
    if (skipped > 0) {
      showAppSnack(
        context,
        skipped == 1
            ? 'استُبعد طلب من الجولة: يوصّله مندوب آخر أو تغيّرت حالته'
            : 'استُبعد $skipped طلبات من الجولة: يوصّلها مندوب آخر أو تغيّرت حالتها',
        type: SnackType.error,
      );
    }
    if (_locked.isEmpty) return; // تُغلق الشاشة من build.
    _heartbeat = Timer.periodic(const Duration(minutes: 1), (_) {
      for (final id in _locked) {
        _repo.heartbeat(id);
      }
    });
    _startSharing();
  }

  /// يكتب لكل عميل كم توصيلة قبله حسب الترتيب اليدوي الحالي، فيرى في
  /// التتبّع «قبلك N توصيلات» بدل وقت وصول مضلِّل.
  void _syncTripPositions(List<Order> orders) {
    var before = 0;
    for (final o in orders) {
      if (o.status != OrderStatus.onTheWay || !_locked.contains(o.id)) continue;
      if (_sentPositions[o.id] != before) {
        _sentPositions[o.id] = before;
        _repo.updateTripPosition(o.id, before);
      }
      before++;
    }
  }

  /// عند مغادرة الجولة: لا نترك عند العملاء ترتيباً قديماً.
  void _resetPositions() {
    for (final e in _sentPositions.entries) {
      if (e.value != 0) _repo.updateTripPosition(e.key, 0);
    }
    _sentPositions.clear();
  }

  double? _distanceTo(Order o) {
    if (_myPos == null) return null;
    const d = Distance();
    return d.as(LengthUnit.Kilometer, _myPos!, _customerOf(o));
  }

  Future<void> _startSharing() async {
    final result =
        await ref.read(locationServiceProvider).requestCurrentPosition();
    if (!mounted) return;
    if (result is LocationDenied) {
      showAppSnack(context, result.message, type: SnackType.error);
      return;
    }
    setState(() => _sharing = true);
    _sub?.cancel();
    _sub = Geolocator.getPositionStream(locationSettings: _locationSettings())
        .listen((pos) {
      _myPos = LatLng(pos.latitude, pos.longitude);
      final repo = ref.read(orderRepositoryProvider);
      // نكتب مرة في الثانية على الأكثر وفقط عند حركة فعلية (لكل الجولة معاً).
      final send = _throttle.shouldSend(_myPos!, DateTime.now());
      // الموقع الحيّ يُكتب للتوصيلة التالية فقط (أول طلب «في الطريق» بالترتيب
      // وقد وصله «لا توصيلات قبلك»). باقي عملاء الجولة يرون «قبلك N توصيلات»
      // بلا موقع، فلا يتتبّع أحدهم المندوب إلى بيوت العملاء الآخرين.
      var nextStopSeen = false;
      for (final o in _liveOrders()) {
        if (o.status == OrderStatus.onTheWay && _locked.contains(o.id)) {
          final isNext = !nextStopSeen;
          nextStopSeen = true;
          if (send && isNext && o.tripStopsBefore == 0) {
            repo
                .updateDriverLocation(o.id, pos.latitude, pos.longitude,
                    speed: pos.speed, heading: pos.heading)
                // رفض لحظي (ترتيب الجولة لم يصل الخادم بعد) يُصحَّح بالتالي.
                .catchError((Object _) {});
          }
          // تنبيه لمسي عند الاقتراب من أي محطة توقّف.
          final d = _distanceTo(o);
          if (d != null && d <= _nearKm && _nearNotified.add(o.id)) {
            HapticFeedback.heavyImpact();
          }
        }
      }
      if (mounted) setState(() {});
    }, onError: (Object _) => _onLocationLost());
  }

  /// انقطع الموقع أثناء التوصيل (أُغلق GPS أو سُحب الإذن): نقول ذلك للمندوب
  /// بدل أن تبقى الشاشة تدّعي البثّ، وزر «تشغيل» يعيده.
  void _onLocationLost() {
    _sub?.cancel();
    _sub = null;
    if (!mounted) return;
    setState(() => _sharing = false);
    showAppSnack(context, 'توقّف الموقع. فعّله من إعدادات الجهاز ثم اضغط «تشغيل».',
        type: SnackType.error);
  }

  LocationSettings _locationSettings() => LiveLocationPolicy.settings(
        notificationTitle: 'غيث — جولة توصيل',
        notificationText: 'يتم بثّ موقعك لعملاء الجولة أثناء التوصيل',
      );

  void _releaseAll() {
    for (final id in _locked) {
      _repo.releaseDelivery(id, _deviceId);
    }
    _locked.clear();
  }

  LatLng _customerOf(Order o) =>
      LatLng(o.latitude ?? 31.9539, o.longitude ?? 35.9106);

  Future<void> _markArrived(Order o) async {
    final ok =
        await ref.read(orderActionsProvider.notifier).markArrived(o.id);
    if (!mounted) return;
    showAppSnack(context, ok ? 'تم إعلام ${o.customerName} بوصولك' : 'تعذّر التنفيذ',
        type: ok ? SnackType.success : SnackType.error);
  }

  /// إن استلم جهاز آخر طلباً من الجولة (انتهى حجزنا ثم حجزه غيرنا) نُخرجه من
  /// جولتنا فوراً كي لا يُكتب موقعان مختلفان لنفس العميل.
  void _dropLostLocks(List<Order> orders) {
    final deviceId = ref.read(deviceIdProvider);
    final lost = [
      for (final o in orders)
        if (_locked.contains(o.id) && o.lockedByOther(deviceId)) o.id
    ];
    if (lost.isEmpty) return;
    setState(() {
      _locked.removeAll(lost);
      _ids.removeWhere(lost.contains);
      for (final id in lost) {
        _sentPositions.remove(id);
      }
    });
    showAppSnack(context, 'استلم مندوب آخر طلباً من جولتك فأُزيل منها',
        type: SnackType.error);
  }

  @override
  Widget build(BuildContext context) {
    // نتابع طلبات المحطة (لا قراءة لمرة واحدة) كي تنعكس «وصلت» والإلغاء
    // فوراً حتى لو كان المندوب واقفاً ولا تصل تحديثات موقع.
    final all = ref.watch(deliveryOrdersProvider).value ?? const <Order>[];
    final orders = _liveOrders(all);
    final active = orders.where(_isActive).toList();
    if (_started && !_ending) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => mounted ? _dropLostLocks(orders) : null);
    }
    final driver = _myPos ??
        (orders.isNotEmpty ? _customerOf(orders.first) : const LatLng(31.95, 35.92));

    // ترتيب العملاء في الجولة يتحدّث مع أي إعادة ترتيب أو وصول.
    if (_started) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => mounted ? _syncTripPositions(orders) : null);
    }

    // ينتهي عند عدم بقاء أي طلب نشط (أو لم يبقَ طلب نستطيع توصيله).
    if (_started && !_ending && active.isEmpty) {
      _ending = true;
      final delivered = orders.isNotEmpty;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && Navigator.of(context).canPop()) {
          _sub?.cancel();
          _releaseAll();
          Navigator.of(context).pop();
          showAppSnack(
              context,
              delivered
                  ? 'انتهت الجولة ✅'
                  : 'لا طلبات متاحة لهذه الجولة',
              type: delivered ? SnackType.success : SnackType.error);
        }
      });
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        iconTheme: const IconThemeData(color: AppColors.navy),
        title: Text('جولة توصيل (${active.length})',
            style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: AppColors.navy)),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Expanded(
            flex: 3,
            child: FlutterMap(
              mapController: _map,
              options: MapOptions(initialCenter: driver, initialZoom: 13),
              children: [
                const AppTileLayer(),
                MarkerLayer(markers: [
                  // موقع المندوب الحقيقي فقط: قبل أول قراءة GPS لا شاحنة على
                  // الخريطة (لا موقع مُختلَق في وسط عمّان).
                  if (_myPos != null)
                  Marker(
                    point: _myPos!,
                    width: 44,
                    height: 44,
                    child: const Icon(Icons.local_shipping,
                        color: AppColors.primary, size: 38),
                  ),
                  for (var i = 0; i < orders.length; i++)
                    Marker(
                      point: _customerOf(orders[i]),
                      width: 34,
                      height: 34,
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _isActive(orders[i])
                              ? AppColors.navy
                              : AppColors.successInk,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: Text('${i + 1}',
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13)),
                      ),
                    ),
                ]),
                const AppMapAttribution(),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                boxShadow: [BoxShadow(color: Color(0x1A0F4C81), blurRadius: 10)],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                    child: Row(
                      children: [
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                              color: _sharing ? AppColors.successInk : AppColors.textSecondary,
                              shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 6),
                        Text(_sharing ? 'يُبثّ موقعك للعملاء' : 'الموقع متوقّف',
                            style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary)),
                        if (!_sharing && _locked.isNotEmpty)
                          TextButton(
                            onPressed: _startSharing,
                            child: const Text('تشغيل'),
                          ),
                        const Expanded(
                          child: Text('اسحب لإعادة الترتيب',
                              textAlign: TextAlign.end,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textSecondary)),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ReorderableListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: orders.length,
                      // onReorderItem يعطي الموضع الجديد مصحّحاً بعد الإزالة.
                      onReorderItem: (oldI, newI) {
                        setState(() {
                          final id = _ids.removeAt(oldI);
                          _ids.insert(newI, id);
                        });
                      },
                      itemBuilder: (_, i) => _stopTile(orders[i], i),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// توقّف لم يُنجز بعد. الجاهز المحجوز لنا يُعدّ نشطاً: إخراجه للتوصيل يُكتب
  /// بمعاملة لا تنعكس محلياً إلا بعد ردّ الخادم، فلا ننهي الجولة قبلها.
  bool _isActive(Order o) =>
      o.status == OrderStatus.onTheWay ||
      (o.status == OrderStatus.ready && _locked.contains(o.id));

  Widget _stopTile(Order o, int i) {
    final done = !_isActive(o);
    final dist = done ? null : _distanceTo(o);
    // قريب من هذا العميل: نبرز التوقّف ليؤكّد المندوب الوصول.
    final near = dist != null && dist <= _nearKm;
    return Container(
      key: ValueKey(o.id),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: done
            ? AppColors.successSoft
            : near
                ? AppColors.successSoft
                : AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: done || near ? AppColors.success.withValues(alpha: 0.4) : AppColors.border,
            width: near ? 1.6 : 1),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: done ? AppColors.successInk : AppColors.navy,
            child: done
                ? const Icon(Icons.check, color: Colors.white, size: 16)
                : Text('${i + 1}',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${o.customerName} · #${o.displayNumber}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(
                    dist == null
                        ? o.addressSummary
                        : near
                            ? 'وصلت تقريباً — أكّد الوصول'
                            : '${dist.toStringAsFixed(1)} كم · ${o.addressSummary}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: near
                            ? AppColors.successInk
                            : AppColors.textSecondary,
                        fontWeight: near ? FontWeight.w700 : FontWeight.normal,
                        fontSize: 12)),
              ],
            ),
          ),
          if (done)
            Text(o.status.label,
                style: const TextStyle(
                    color: AppColors.successInk,
                    fontSize: 12,
                    fontWeight: FontWeight.bold))
          else if (near)
            ElevatedButton(
              onPressed: () => _markArrived(o),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.successInk,
                foregroundColor: Colors.white,
                visualDensity: VisualDensity.compact,
              ),
              child: const Text('وصلت'),
            )
          else
            OutlinedButton(
              onPressed: () => _markArrived(o),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                visualDensity: VisualDensity.compact,
              ),
              child: const Text('وصلت'),
            ),
        ],
      ),
    );
  }
}
