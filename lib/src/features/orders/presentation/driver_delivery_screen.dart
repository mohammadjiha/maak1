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
import '../../../core/routing/route_path.dart';
import '../../../core/routing/route_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../../drivers/application/driver_providers.dart';
import '../../drivers/domain/station_driver.dart';
import '../application/live_location.dart';
import '../application/order_providers.dart';
import '../data/order_repository.dart';
import '../domain/order.dart';
import 'widgets/cancel_reason_sheet.dart';
import 'widgets/cash_confirm.dart';

/// شاشة صاحب المحطة أثناء التوصيل: تبثّ موقع الجهاز لحظياً إلى وثيقة الطلب،
/// فيراه العميل يتحرّك على الخريطة، وفيها زر تأكيد الوصول.
class DriverDeliveryScreen extends ConsumerStatefulWidget {
  const DriverDeliveryScreen(
      {super.key, required this.order, this.asDriver = false});

  final Order order;

  /// يفتحها مندوب بحسابه المستقل (لا صاحب المحطة): يؤكد التسليم بنفسه بعد
  /// الوصول، ويُنسب التسليم إليه.
  final bool asDriver;

  @override
  ConsumerState<DriverDeliveryScreen> createState() =>
      _DriverDeliveryScreenState();
}

class _DriverDeliveryScreenState extends ConsumerState<DriverDeliveryScreen> {
  final _map = MapController();
  StreamSubscription<Position>? _sub;
  final _throttle = LiveLocationThrottle();
  LatLng? _myPos;
  bool _sharing = false;

  /// قفل التوصيل: هل يملك هذا الجهاز حجز بثّ موقع هذا الطلب؟
  bool _hasLock = false;
  bool _lockChecked = false;
  bool _claiming = false; // يمنع محاولات حجز متزامنة.

  /// نبض كل دقيقة يُبقي الحجز حيّاً ولو كان المندوب واقفاً (لا تحديثات موقع).
  Timer? _heartbeat;

  /// نبّهنا المندوب أنه وصل تقريباً (مرة واحدة).
  bool _nearNotified = false;

  /// المسافة التي نعتبر عندها المندوب «وصل تقريباً».
  static const _nearKm = 0.15;

  // مسار الطرق من OSRM؛ موقع المندوب يُثبَّت عليه ويُعاد التوجيه إن خرج عنه.
  RoutePath? _path;
  bool _routing = false;
  DateTime? _lastRouteAt;

  /// أبعد مسافة (م) بين GPS والطريق قبل إعادة حساب المسار.
  static const _offRouteM = 35.0;

  Future<void> _maybeReroute(LatLng from, LatLng to) async {
    if (_routing) return;
    const d = Distance();
    if (d.as(LengthUnit.Meter, from, to) < 30) return;
    final last = _lastRouteAt;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 3)) {
      return;
    }
    _routing = true;
    _lastRouteAt = DateTime.now();
    final result = await ref.read(routeServiceProvider).route(from, to);
    _routing = false;
    if (!mounted || result == null || result.points.length < 2) return;
    setState(() => _path = RoutePath(result.points));
  }

  Order get order => widget.order;

  // يُحفظان عند الفتح: `ref` لا يجوز استعماله داخل dispose (يرمي استثناءً
  // فيبقى الطلب محجوزاً ولا تُغلق الخريطة).
  late final OrderRepository _repo = ref.read(orderRepositoryProvider);
  late final String _deviceId = ref.read(deviceIdProvider);

  LatLng get _customer =>
      LatLng(order.latitude ?? 31.9539, order.longitude ?? 35.9106);

  @override
  void initState() {
    super.initState();
    _repo;
    _deviceId;
    WidgetsBinding.instance.addPostFrameCallback((_) => _claimThenShare());
  }

  @override
  void dispose() {
    _heartbeat?.cancel();
    _sub?.cancel();
    // نحرّر قفل التوصيل عند الخروج ليستطيع جهاز آخر متابعة الطلب لاحقاً.
    if (_hasLock) {
      _repo.releaseDelivery(order.id, _deviceId);
    }
    _map.dispose();
    super.dispose();
  }

  /// يحاول حجز التوصيل لهذا الجهاز؛ يبدأ البثّ فقط إن نجح الحجز وكان الطلب
  /// في نافذة «في الطريق» (لا نبثّ قبل الانطلاق أو بعد الوصول).
  Future<void> _claimThenShare() async {
    if (_claiming || _hasLock) return; // حجز واحد يكفي.
    final status =
        ref.read(orderStreamProvider(order.id)).value?.status ?? order.status;
    // قبل «في الطريق» (أو قبل أن يصل تحديث الإخراج من الخادم) لا نحجز،
    // ولا نعرض تنبيه «جهاز آخر»؛ المستمع أدناه يحجز حين تتغيّر الحالة.
    if (status != OrderStatus.onTheWay) return;
    _claiming = true;
    final ok = await _repo.claimDelivery(order.id, _deviceId);
    _claiming = false;
    if (!mounted) {
      // أُغلقت الشاشة أثناء الحجز: لا نتركه معلّقاً على هذا الجهاز.
      if (ok) _repo.releaseDelivery(order.id, _deviceId);
      return;
    }
    setState(() {
      _hasLock = ok;
      _lockChecked = true;
    });
    if (ok) {
      // توصيل منفرد: لا توصيلات قبل هذا العميل (يمسح ترتيب جولة سابقة).
      _repo.updateTripPosition(order.id, 0);
      _heartbeat?.cancel();
      _heartbeat = Timer.periodic(
          const Duration(minutes: 1), (_) => _repo.heartbeat(order.id));
      _startSharing();
    }
  }

  /// يوقف البثّ ويحرّر قفل الطلب فوراً (يُستدعى عند مغادرة نافذة «في الطريق»).
  void _stopAndRelease() {
    if (!_sharing && !_hasLock) return;
    _heartbeat?.cancel();
    _stopSharing();
    if (_hasLock) {
      _repo.releaseDelivery(order.id, _deviceId);
      _hasLock = false;
    }
  }

  Future<void> _startSharing() async {
    // نضمن الإذن أولاً عبر خدمة الموقع.
    final result =
        await ref.read(locationServiceProvider).requestCurrentPosition();
    if (!mounted) return;
    if (result is LocationDenied) {
      showAppSnack(context, result.message);
      return;
    }

    setState(() => _sharing = true);
    _sub?.cancel();
    _sub = Geolocator.getPositionStream(
      locationSettings: _locationSettings(),
    ).listen((pos) {
      _myPos = LatLng(pos.latitude, pos.longitude);
      // نكتب مرة في الثانية على الأكثر وفقط عند حركة فعلية.
      if (_throttle.shouldSend(_myPos!, DateTime.now())) {
        ref.read(orderRepositoryProvider).updateDriverLocation(
              order.id,
              pos.latitude,
              pos.longitude,
              speed: pos.speed,
              heading: pos.heading,
            );
      }
      // تنبيه لمسي مرة واحدة عند الاقتراب من بيت العميل.
      final d = _distanceKm;
      if (!_nearNotified && d != null && d <= _nearKm) {
        _nearNotified = true;
        HapticFeedback.heavyImpact();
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
        notificationTitle: 'غيث — مشاركة موقع التوصيل',
        notificationText: 'يتم بثّ موقعك للعميل أثناء توصيل الطلب',
      );

  void _stopSharing() {
    _sub?.cancel();
    _sub = null;
    _throttle.reset();
    if (mounted) setState(() => _sharing = false);
  }

  double? get _distanceKm {
    if (_myPos == null) return null;
    const d = Distance();
    return d.as(LengthUnit.Kilometer, _myPos!, _customer);
  }

  @override
  Widget build(BuildContext context) {
    // يتابع حالة الطلب لحظياً:
    // - عند دخوله «في الطريق» (بما فيه لو فُتحت الشاشة قبل وصول تحديث الحالة)
    //   يبدأ الحجز والبثّ تلقائياً.
    // - وعند مغادرته «في الطريق» (وصل/تم/أُلغي) يوقف البثّ فوراً فلا يُشارَك
    //   الموقع خارج نافذة التوصيل الفعلية.
    ref.listen<AsyncValue<Order?>>(orderStreamProvider(order.id), (_, next) {
      final s = next.value?.status;
      // انتهى حجزنا (توقّف النبض طويلاً) واستلم الطلبَ جهازٌ آخر: نتوقّف عن
      // البثّ فوراً كي لا يرى العميل مركبتين تتبادلان الموقع.
      if (_hasLock &&
          next.value?.lockedByOther(ref.read(deviceIdProvider)) == true) {
        _heartbeat?.cancel();
        _stopSharing();
        setState(() => _hasLock = false);
        return;
      }
      if (s == OrderStatus.onTheWay) {
        // لا نحاول الحجز مع كل تحديث موقع يكتبه جهاز آخر يحمل الحجز.
        final other =
            next.value?.lockedByOther(ref.read(deviceIdProvider)) ?? false;
        if (!_sharing && !_hasLock && !other) _claimThenShare();
      } else if (s != null) {
        _stopAndRelease();
      }
    });

    final live = ref.watch(orderStreamProvider(order.id)).value ?? order;
    final arrived = live.status == OrderStatus.arrived;
    final delivered = live.status == OrderStatus.delivered;
    final driver = _myPos ??
        (live.driverLat != null && live.driverLng != null
            ? LatLng(live.driverLat!, live.driverLng!)
            : _customer);

    // نثبّت المركبة على الطريق ونرسم ما تبقّى منه فقط؛ إن خرج المندوب عن
    // المسار نعيد حسابه من موقعه بدل رسم خط مستقيم.
    final path = _path;
    final snap = path?.snap(driver);
    final onRoute = snap != null && snap.offset <= _offRouteM;
    if (!onRoute) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _maybeReroute(driver, _customer));
    }
    final shownDriver = onRoute ? snap.point : driver;
    final routePoints = path == null
        ? const <LatLng>[]
        : onRoute
            ? path.remainingFrom(snap.along)
            : path.points;
    final routeLeftKm = onRoute ? (path!.length - snap.along) / 1000 : null;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('التوصيل المباشر'),
        centerTitle: true,
      ),
      body: Column(
        children: [
          if (_lockChecked && !_hasLock)
            Container(
              width: double.infinity,
              color: AppColors.warningSoft,
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const Icon(Icons.lock_outline,
                      color: AppColors.warning, size: 20),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'هذا الطلب قيد التوصيل من جهاز آخر — لن يُبثّ موقعك من هنا.',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                  TextButton(
                    onPressed: _claimThenShare,
                    child: const Text('محاولة الاستلام'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: FlutterMap(
              mapController: _map,
              options: MapOptions(initialCenter: driver, initialZoom: 14),
              children: [
                const AppTileLayer(),
                if (routePoints.length >= 2)
                  PolylineLayer(polylines: [
                    Polyline(
                        points: routePoints,
                        color: AppColors.primary,
                        strokeWidth: 5),
                  ]),
                MarkerLayer(markers: [
                  Marker(
                    point: _customer,
                    width: 40,
                    height: 40,
                    child: const Icon(Icons.home,
                        color: AppColors.navy, size: 34),
                  ),
                  Marker(
                    point: shownDriver,
                    width: 44,
                    height: 44,
                    child: const Icon(Icons.local_shipping,
                        color: AppColors.primary, size: 38),
                  ),
                ]),
                const AppMapAttribution(),
              ],
            ),
          ),
          _panel(live, arrived, delivered, routeLeftKm),
        ],
      ),
    );
  }

  Widget _panel(
      Order live, bool arrived, bool delivered, double? routeLeftKm) {
    final dist = routeLeftKm ?? _distanceKm;
    // القرب بالخط المباشر (أدق من مسافة الطرق القديمة عند الاقتراب).
    final near = (_distanceKm ?? double.infinity) <= _nearKm;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
              color: Color(0x1F0F4C81), blurRadius: 28, offset: Offset(0, -6)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: _sharing ? AppColors.successInk : AppColors.textSecondary,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(_sharing ? 'يتم بثّ موقعك للعميل' : 'الموقع متوقّف',
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textSecondary)),
                if (!_sharing && _hasLock)
                  TextButton(
                    onPressed: _startSharing,
                    child: const Text('تشغيل'),
                  ),
                Expanded(
                  child: dist == null
                      ? const SizedBox()
                      : Text('يبعد ${dist.toStringAsFixed(1)} كم عن العميل',
                          textAlign: TextAlign.end,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.navy,
                              fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // قريب من بيت العميل: نذكّره بتأكيد الوصول.
            if (!delivered && !arrived && near) ...[
              Container(
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: AppColors.successSoft,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.success.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.near_me, color: AppColors.successInk, size: 18),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'وصلت تقريباً لبيت العميل — أكّد الوصول ليُنبَّه العميل.',
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (delivered)
              _doneBox('تم تسليم الطلب')
            else if (arrived && widget.asDriver)
              SizedBox(
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: () => _confirmDelivered(order),
                  icon: const Icon(Icons.check_circle, color: Colors.white),
                  label: const Text('تأكيد التسليم',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.successInk,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              )
            else if (arrived)
              _doneBox('بانتظار تأكيد العميل للاستلام')
            else
              SizedBox(
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: _hasLock
                      ? () async {
                    final ok = await ref
                        .read(orderActionsProvider.notifier)
                        .markArrived(order.id);
                    if (!mounted) return;
                    if (ok) {
                      _heartbeat?.cancel();
                      _stopSharing();
                      // نحرّر القفل بعد الوصول.
                      ref.read(orderRepositoryProvider).releaseDelivery(
                          order.id, ref.read(deviceIdProvider));
                    }
                    showAppSnack(
                      context,
                      ok ? 'تم إعلام العميل بالوصول' : 'تعذّر التنفيذ، حاول مجدداً',
                      type: ok ? SnackType.success : SnackType.error,
                    );
                  }
                      : null,
                  icon: const Icon(Icons.pin_drop, color: Colors.white),
                  label: const Text('تأكيد وصول المركبة',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: near
                        ? AppColors.successInk
                        : AppColors.navy,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            if (live.status == OrderStatus.onTheWay ||
                live.status == OrderStatus.arrived)
              TextButton.icon(
                onPressed: () => _reportIssue(order),
                icon: const Icon(Icons.report_problem_outlined,
                    color: AppColors.danger, size: 18),
                label: const Text('تعذّر التوصيل',
                    style: TextStyle(color: AppColors.danger)),
              ),
          ],
        ),
      ),
    );
  }

  /// المندوب يسلّم الطلب بيده ويؤكد (قد لا يؤكد العميل من تطبيقه).
  Future<void> _confirmDelivered(Order order) async {
    var cash = false;
    if (order.paymentMethod == PaymentMethod.cash) {
      final answer = await askCashReceived(context, order);
      if (answer == null || !mounted) return;
      cash = answer;
    }
    final ok = await ref
        .read(driverActionsProvider.notifier)
        .confirmDelivered(order.id, cashReceived: cash);
    if (!mounted) return;
    showAppSnack(context, ok ? 'تم تسليم الطلب' : 'تعذّر التأكيد، حاول مجدداً',
        type: ok ? SnackType.success : SnackType.error);
  }

  /// تعذّر التوصيل: يعود الطلب للمحطة «جاهز» مع السبب، ويتوقف البثّ.
  Future<void> _reportIssue(Order order) async {
    final reason = await showCancelReasonSheet(
      context,
      title: 'تعذّر التوصيل',
      confirmLabel: 'إبلاغ المحطة',
      subtitle: 'يعود الطلب للمحطة لتعيد إسناده أو تتواصل مع العميل.',
      reasons: kDeliveryIssueReasons,
    );
    if (reason == null || !mounted) return;
    final ok =
        await ref.read(driverActionsProvider.notifier).reportIssue(order.id, reason);
    if (!mounted) return;
    if (ok) {
      _stopAndRelease();
      Navigator.of(context).maybePop();
    }
    showAppSnack(
        context, ok ? 'أُبلغت المحطة بتعذّر التوصيل' : 'تعذّر الإبلاغ، حاول مجدداً',
        type: ok ? SnackType.success : SnackType.error);
  }

  Widget _doneBox(String text) => Container(
        height: 50,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(text,
            style: const TextStyle(
                color: AppColors.navy, fontWeight: FontWeight.bold)),
      );
}
