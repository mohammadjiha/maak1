import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/ui/app_dialogs.dart';
import '../../../core/map/app_map_layers.dart';
import '../../../core/routing/route_path.dart';
import '../../../core/routing/route_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/ds.dart';
import '../../chat/application/chat_providers.dart';
import '../../chat/domain/chat_message.dart';
import '../../stations/application/station_providers.dart';
import '../application/live_location.dart';
import '../application/order_providers.dart';
import '../domain/order.dart';
import 'chat_screen.dart';
import 'widgets/order_ui.dart';
import '../../../core/persistence/screen_journal.dart';

/// تتبّع حقيقي: يقرأ موقع السائق لحظياً من وثيقة الطلب في Firestore ويعرضه
/// على الخريطة مع مسافة ووقت وصول محسوبين، بلا أي محاكاة.
class OrderTrackingScreen extends ConsumerStatefulWidget {
  const OrderTrackingScreen({super.key, required this.order});

  final Order order;

  @override
  ConsumerState<OrderTrackingScreen> createState() =>
      _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends ConsumerState<OrderTrackingScreen>
    with SingleTickerProviderStateMixin {
  final _map = MapController();
  bool _promptedForArrival = false;
  bool _fittedOnce = false;

  // المركبة تتحرّك على خط الطريق نفسه: نُسقط كل موقع يصل على مسار OSRM
  // ونحرّكها على منحنياته بين التحديثات، والكاميرا تلحقها.
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  )..addListener(_onAnimTick);
  bool _follow = true;
  bool _mapReady = false;

  // يعيد البناء دورياً ليبقى «آخر تحديث منذ…» صحيحاً.
  Timer? _clock;

  /// أبعد مسافة (م) بين GPS والطريق قبل اعتبار المندوب خارج المسار.
  static const _offRouteM = 35.0;

  /// اهتزاز GPS للخلف أقل من هذا (م) يُتجاهل فلا ترجع المركبة.
  static const _jitterM = 15.0;

  // مسار الطرق الحقيقي من OSRM.
  RoutePath? _path;
  double? _routeDurationMin;
  bool _routing = false;
  DateTime? _lastRouteAt;

  // موضع المركبة على المسار (أمتار من بدايته) أثناء الحركة.
  double _fromAlong = 0;
  double _toAlong = 0;

  // احتياط حين لا يتوفّر مسار بعد (فشل OSRM): حركة بين نقطتين.
  LatLng? _fromPos;
  LatLng? _toPos;

  // آخر موقع خام وصل ووقت وصوله لضبط مدّة الحركة على إيقاع التحديثات.
  LatLng? _lastFix;
  DateTime? _lastFixAt;

  bool get _onPath => _path != null && _toPos == null;

  /// آخر موقع وصل قديم (انقطاع إشارة): لا نحرّك الكاميرا ولا نقدّر.
  bool _lastFixStale = false;

  double get _shownAlong =>
      _fromAlong + (_toAlong - _fromAlong) * _anim.value;

  LatLng? get _shownDriver {
    if (_onPath) return _path!.pointAt(_shownAlong);
    if (_fromPos == null || _toPos == null) return _toPos;
    final t = _anim.value; // خطّي: حركة متّصلة بلا توقّف بين التحديثات.
    return LatLng(
      _fromPos!.latitude + (_toPos!.latitude - _fromPos!.latitude) * t,
      _fromPos!.longitude + (_toPos!.longitude - _fromPos!.longitude) * t,
    );
  }

  void _onAnimTick() {
    if (!mounted) return;
    final p = _shownDriver;
    if (_follow && _mapReady && p != null && !_lastFixStale) {
      _map.move(p, _map.camera.zoom);
    }
    setState(() {});
  }

  /// مدّة الحركة = الفاصل بين آخر تحديثين، فتصل المركبة مع وصول التالي
  /// وتبدو حركتها متّصلة.
  Duration _stepDuration() {
    final now = DateTime.now();
    final gap = _lastFixAt == null
        ? 1000
        : now.difference(_lastFixAt!).inMilliseconds.clamp(500, 4000);
    _lastFixAt = now;
    return Duration(milliseconds: gap);
  }

  /// يستقبل موقعاً جديداً للمندوب ويثبّته على الطريق.
  ///
  /// لا نعرض المركبة حيث كانت لحظة الإرسال بل حيث يُتوقّع أن تكون حين يصل
  /// التحديث التالي (بسرعتها على الطريق نفسه)، فتبدو الحركة لحظية ومتّصلة
  /// بدل أن تتأخّر عن الواقع بفاصل تحديث كامل. التحديث التالي يصحّح أي فرق.
  void _onDriverFix(LatLng raw, LatLng customer,
      {double? speed, double? heading}) {
    if (_lastFix != null &&
        const Distance().as(LengthUnit.Meter, _lastFix!, raw) < 1) {
      return;
    }
    final first = _lastFix == null;
    _lastFix = raw;
    final duration = _stepDuration();
    final leadSec = duration.inMilliseconds / 1000;

    final path = _path;
    if (path != null) {
      final current = _onPath ? _shownAlong : 0.0;
      // نبحث أولاً من الموضع الحالي فصاعداً، ثم في كامل المسار.
      var snap = path.snap(raw, fromAlong: math.max(0, current - 40));
      if (snap == null || snap.offset > _offRouteM) snap = path.snap(raw);
      if (snap != null && snap.offset <= _offRouteM) {
        final lead = LiveLocationPolicy.leadMeters(speed, leadSec);
        var target = math.min(path.length, snap.along + lead);
        // لا نرجع المركبة للخلف بسبب اهتزاز GPS أو تقدير سبق الواقع قليلاً
        // (توقّف مفاجئ): تنتظر مكانها حتى يلحقها الموقع الحقيقي.
        if (target < current && current - target < _jitterM + lead + 10) {
          target = current;
        }
        _fromAlong = first || !_onPath ? target : current;
        _toAlong = target;
        _fromPos = null;
        _toPos = null;
        _anim.duration = duration;
        _anim.forward(from: 0);
        return;
      }
    }

    // لا مسار أو خرج المندوب عنه: نعيد التوجيه من موقعه الحالي.
    _maybeReroute(raw, customer);
    if (_path == null) {
      _fromPos = _shownDriver ?? raw;
      _toPos = LiveLocationPolicy.projectAhead(raw,
          speed: speed, heading: heading, seconds: leadSec);
      _anim.duration = duration;
      _anim.forward(from: 0);
    }
  }

  /// يجلب مسار الطرق من [from] إلى العميل (بحدّ طلب كل 15 ثانية لاحترام
  /// خادم OSRM) ثم يضع المركبة على المسار الجديد.
  Future<void> _maybeReroute(LatLng from, LatLng customer) async {
    if (_routing) return;
    if (const Distance().as(LengthUnit.Meter, from, customer) < 30) return;
    final last = _lastRouteAt;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 15)) {
      return;
    }
    _routing = true;
    _lastRouteAt = DateTime.now();
    final result = await ref.read(routeServiceProvider).route(from, customer);
    _routing = false;
    if (!mounted || result == null || result.points.length < 2) return;

    final path = RoutePath(result.points);
    // نُكمل الحركة من حيث تظهر المركبة الآن إن كانت على المسار الجديد.
    final shown = _shownDriver;
    final fix = _lastFix;
    final startSnap = shown == null ? null : path.snap(shown);
    final fixSnap = fix == null ? null : path.snap(fix);
    setState(() {
      _path = path;
      _routeDurationMin = result.durationMin;
      _toAlong = fixSnap?.along ?? 0;
      _fromAlong = startSnap != null && startSnap.offset <= _offRouteM
          ? startSnap.along
          : _toAlong;
      _fromPos = null;
      _toPos = null;
    });
    _anim.forward(from: 0);
  }

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(
        const Duration(seconds: 30), (_) => mounted ? setState(() {}) : null);
  }

  /// عنوان التوصيل المحفوظ في الطلب (لا موقع جهاز العميل الحالي). لا
  /// إحداثيات افتراضية: طلب بلا موقع لا يُرسم له دبوس وهمي.
  LatLng? _customerOf(Order o) => o.latitude != null && o.longitude != null
      ? LatLng(o.latitude!, o.longitude!)
      : null;

  @override
  void dispose() {
    _clock?.cancel();
    _anim.dispose();
    _map.dispose();
    super.dispose();
  }

  /// «آخر تحديث للموقع» بصيغة مقروءة، أو null إن لم يصل موقع بعد.
  String? _lastUpdateText(Order live) {
    final at = live.driverLocationAt;
    if (at == null) return null;
    final mins = DateTime.now().difference(at).inMinutes;
    if (mins < 1) return 'آخر تحديث للموقع: الآن';
    return 'آخر تحديث للموقع: منذ $mins د';
  }

  /// إشارة المندوب منقطعة إن لم يصل موقع منذ دقيقتين أثناء التوصيل.
  bool _signalStale(Order live) {
    final at = live.driverLocationAt;
    if (live.status != OrderStatus.onTheWay || at == null) return false;
    return DateTime.now().difference(at) > const Duration(minutes: 2);
  }

  void _fit(List<LatLng> points) {
    if (points.length < 2) return;
    _map.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(points),
        padding: const EdgeInsets.all(60),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // شاشة قابلة للاستعادة عند فتح التطبيق من جديد (معرّفات فقط).
    return TrackedScreen(
      role: JournalRole.customer,
      screen: ScreenRef(ScreenKind.orderTracking, {'order': widget.order.id}),
      child: _buildScreen(context),
    );
  }

  Widget _buildScreen(BuildContext context) {
    final live =
        ref.watch(orderStreamProvider(widget.order.id)).value ?? widget.order;

    // ثلاثة مواقع منفصلة لا يحلّ أحدها محل الآخر:
    // - المحطة: نسخة موقعها المسجّل وقت الطلب (ثابتة، لا تتحرّك مع أي جهاز).
    // - عنوان التوصيل: الوجهة المحفوظة في الطلب.
    // - المندوب: آخر موقع حيّ كتبه جهاز التوصيل، وحده يتحرّك.
    final customer = _customerOf(live) ?? _customerOf(widget.order);
    final station = live.stationLat != null && live.stationLng != null
        ? LatLng(live.stationLat!, live.stationLng!)
        : null;
    final hasDriver = live.driverLat != null && live.driverLng != null;
    final driver =
        hasDriver ? LatLng(live.driverLat!, live.driverLng!) : null;

    final arrived = live.status == OrderStatus.arrived;
    final delivered = live.status == OrderStatus.delivered;
    final currentStep = live.status.stepIndex;
    // في جولة مجمّعة: كم توصيلة قبل هذا العميل.
    final stopsBefore =
        live.status == OrderStatus.onTheWay ? live.tripStopsBefore : 0;
    // المركبة تظهر فقط بموقع حقيقي، والطلب «في الطريق» وهو التوصيلة التالية
    // (أو وصل المندوب). قبل ذلك لا نعرضها، فلا يرى العميل المندوب عند بيوت
    // عملاء آخرين في الجولة، ولا مركبة وهمية عند المحطة.
    final driverVisible = driver != null &&
        ((live.status == OrderStatus.onTheWay && stopsBefore == 0) || arrived);

    // كل موقع جديد يصل من Firestore يُثبَّت على الطريق ويتحرّك عليه.
    if (driverVisible && customer != null && driver != _lastFix) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _onDriverFix(driver, customer,
              speed: live.driverSpeed, heading: live.driverHeading);
        }
      });
    }
    // إشارة منقطعة: نثبّت المركبة على آخر موقع حقيقي بلا أي تقدير للأمام.
    final stale = _signalStale(live);
    _lastFixStale = stale;
    final shownDriver = driver == null
        ? null
        : stale
            ? driver
            : (_shownDriver ?? driver);

    const distance = Distance();
    final distKm = driverVisible && customer != null
        ? distance.as(LengthUnit.Kilometer, driver, customer)
        : null;
    final etaMin =
        distKm == null ? null : (distKm / 30 * 60).ceil().clamp(1, 999);

    // المتبقّي على الطريق فعلاً (لا بالخط المستقيم) والوقت بنسبته من زمن OSRM.
    final path = _path;
    double? routeLeftKm;
    int? routeEtaMin;
    if (path != null && path.length > 0) {
      final leftM = path.length - (_onPath ? _toAlong : 0);
      routeLeftKm = leftM / 1000;
      if (_routeDurationMin != null) {
        routeEtaMin =
            (_routeDurationMin! * leftM / path.length).ceil().clamp(1, 999);
      }
    }
    // لا وقت وصول بلا موقع حقيقي للمندوب، ولا وقت «مباشر» يتجاهل توصيلات
    // قبل هذا العميل في الجولة.
    final showDistKm = driverVisible ? (routeLeftKm ?? distKm) : null;
    final showEtaMin = driverVisible ? (routeEtaMin ?? etaMin) : null;
    final etaIsRough = routeEtaMin == null;
    // نرسم ما تبقّى من الطريق أمام المركبة فقط، ولا خط مستقيم أبداً.
    final routePoints = path == null
        ? const <LatLng>[]
        : driverVisible && _onPath
            ? path.remainingFrom(_shownAlong)
            : path.points;
    // اتجاه الشاحنة مع اتجاه الطريق (الأيقونة تتّجه شرقاً).
    final headingWest =
        !stale && _onPath && path!.bearingAt(_shownAlong) > 180;
    final fitPoints = <LatLng>[?customer, ?station, ?driver];

    // ملاءمة الكاميرا مرة واحدة، ثم يترك التحكم للمستخدم.
    if (!_fittedOnce) {
      _fittedOnce = true;
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _fit(fitPoints));
    }

    // تأكيد الاستلام الإلزامي عند الوصول الفعلي.
    if (arrived && !_promptedForArrival) {
      _promptedForArrival = true;
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _promptReceipt(live));
    }
    if (!arrived) _promptedForArrival = false;

    final topInset = MediaQuery.paddingOf(context).top;
    final statusLine = delivered
        ? 'تم تسليم الطلب'
        : arrived
            ? 'وصل المندوب — أكّد الاستلام'
            : live.status == OrderStatus.onTheWay
                ? (stopsBefore > 0
                    ? 'قبلك $stopsBefore ${stopsBefore == 1 ? 'توصيلة' : 'توصيلات'} بالجولة'
                    : 'المندوب في الطريق إليك')
                : live.status == OrderStatus.cancelled
                    ? 'أُلغي الطلب'
                    : live.status == OrderStatus.pending
                        ? 'بانتظار قبول المحطة'
                        : 'يجري تجهيز طلبك';

    return Scaffold(
      backgroundColor: AppColors.background,
      bottomNavigationBar: arrived ? _confirmBar(live) : null,
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: driver ??
                  customer ??
                  station ??
                  const LatLng(31.9539, 35.9106),
              initialZoom: 13,
              onMapReady: () => _mapReady = true,
              // سحب الخريطة يدوياً يوقف اللحاق بالمركبة (زر لإعادته).
              onPositionChanged: (_, hasGesture) {
                if (hasGesture && _follow) setState(() => _follow = false);
              },
            ),
            children: [
              const AppTileLayer(),
              // لا مسار بعد انتهاء الطلب (تسليم/إلغاء).
              if (live.status.isOpen &&
                  driverVisible &&
                  routePoints.length >= 2)
                PolylineLayer(polylines: [
                  Polyline(
                      points: routePoints,
                      color: AppColors.primary,
                      strokeWidth: 5),
                ]),
              MarkerLayer(markers: [
                if (station != null)
                  Marker(
                      point: station,
                      width: 36,
                      height: 36,
                      child: const Tooltip(
                        message: 'المحطة',
                        child: _MapIcon(
                            icon: Icons.water_drop,
                            color: AppColors.primaryDark),
                      )),
                if (customer != null)
                  Marker(
                      point: customer,
                      width: 36,
                      height: 36,
                      child: const Tooltip(
                        message: 'عنوان التوصيل',
                        child: _MapIcon(
                            icon: Icons.home, color: AppColors.navy),
                      )),
                // مركبة التوصيل تظهر فقط أثناء «في الطريق» أو عند الوصول —
                // لا قبل الانطلاق ولا بعد التسليم.
                if (driverVisible && shownDriver != null)
                  Marker(
                      point: shownDriver,
                      width: 48,
                      height: 48,
                      child: Opacity(
                        // آخر موقع قديم يُعرض باهتاً لا كأنه الموقع الحالي.
                        opacity: stale ? 0.55 : 1,
                        child: Tooltip(
                          message: 'مندوب التوصيل',
                          child: Transform.flip(
                            flipX: headingWest,
                            child: const _MapIcon(
                                icon: Icons.local_shipping,
                                color: AppColors.primary,
                                isLarge: true),
                          ),
                        ),
                      )),
              ]),
              AppMapAttribution(
                alignment: Alignment.topLeft,
                padding: EdgeInsets.only(top: topInset + 112, left: 8),
              ),
            ],
          ),

          // رأس عائم: رجوع + بطاقة الحالة ورقم الطلب.
          Positioned(
            top: topInset + 10,
            left: 16,
            right: 16,
            child: Row(
              children: [
                AppIconButton(
                  icon: Icons.arrow_back_rounded,
                  tooltip: 'رجوع',
                  size: 46,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: AppShadows.md,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                statusLine,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                '${live.displayNumber} · ${live.stationName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        OrderStatusBadge(status: live.status),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          DraggableScrollableSheet(
            initialChildSize: 0.42,
            minChildSize: 0.25,
            maxChildSize: 0.7,
            builder: (context, scrollController) {
              return Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: AppRadius.sheet,
                  boxShadow: AppShadows.lg,
                ),
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                            color: AppColors.dotInactive,
                            borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                    _EtaBlock(
                      order: live,
                      etaMin: showEtaMin,
                      distKm: showDistKm,
                      rough: etaIsRough,
                      stopsBefore: stopsBefore,
                    ),
                    const SizedBox(height: 18),
                    if (live.status != OrderStatus.cancelled) ...[
                      _TrackingStepper(currentStep: currentStep),
                      const SizedBox(height: 20),
                    ],
                    _driverCard(live),
                    const SizedBox(height: 12),
                    Theme(
                      data: Theme.of(context)
                          .copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        title: const Text('تفاصيل الطلب',
                            style: TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 14)),
                        subtitle: Text(
                            '${live.itemCount} قطع · الإجمالي ${live.total.toStringAsFixed(2)} د.أ',
                            style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textSecondary)),
                        collapsedBackgroundColor: AppColors.background,
                        backgroundColor: AppColors.background,
                        collapsedShape: const RoundedRectangleBorder(
                            borderRadius: AppRadius.control),
                        shape: const RoundedRectangleBorder(
                            borderRadius: AppRadius.control),
                        childrenPadding: const EdgeInsets.all(16),
                        children: live.items
                            .map((item) => Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                            '${item.name} ×${item.quantity}',
                                            style:
                                                const TextStyle(fontSize: 13)),
                                      ),
                                      Text(
                                          '${item.total.toStringAsFixed(2)} د.أ',
                                          style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600)),
                                    ],
                                  ),
                                ))
                            .toList(),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          // آخر تحديث لموقع المندوب + تحذير عند انقطاع إشارته.
          if (driverVisible && _lastUpdateText(live) != null)
            Positioned(
              top: topInset + 72,
              left: 16,
              right: 16,
              child: Align(
                alignment: Alignment.center,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _signalStale(live)
                        ? AppColors.warningSoft
                        : Colors.white.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: AppShadows.sm,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _signalStale(live)
                            ? Icons.signal_cellular_connected_no_internet_4_bar
                            : Icons.gps_fixed,
                        size: 14,
                        color: _signalStale(live)
                            ? AppColors.warning
                            : AppColors.success,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _signalStale(live)
                            ? 'قد تكون إشارة المندوب ضعيفة — ${_lastUpdateText(live)!.replaceFirst('آخر تحديث للموقع: ', 'آخر موقع ')}'
                            : _lastUpdateText(live)!,
                        style: TextStyle(
                          fontSize: 11,
                          color: _signalStale(live)
                              ? AppColors.warningInk
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // أزرار الكاميرا: عرض الكل، واللحاق بالمركبة.
          Positioned(
            right: 16,
            bottom: MediaQuery.of(context).size.height * 0.42 + 16,
            child: Column(
              children: [
                if (driverVisible) ...[
                  AppIconButton(
                    icon: Icons.navigation_rounded,
                    tooltip: 'تتبّع المركبة',
                    size: 46,
                    background: _follow ? AppColors.primary : AppColors.surface,
                    color: _follow ? Colors.white : AppColors.textPrimary,
                    onTap: () {
                      setState(() => _follow = true);
                      if (_mapReady && shownDriver != null) {
                        _map.move(shownDriver, 15);
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                ],
                AppIconButton(
                  icon: Icons.zoom_out_map_rounded,
                  tooltip: 'عرض الكل',
                  size: 46,
                  onTap: () {
                    setState(() => _follow = false);
                    _fit(<LatLng>[?customer, ?station, ?shownDriver]);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _driverCard(Order live) {
    final hasDriver = (live.driverName ?? '').isNotEmpty;
    final initial = hasDriver ? live.driverName!.characters.first : '';

    // رقم المحطة الحالي يغلب الرقم المحفوظ في الطلب وقت إنشائه، فلو غيّرت
    // المحطة رقمها أثناء الطلب يتصل العميل بالرقم الصحيح.
    final stationPhone =
        ref.watch(stationProvider(live.stationId)).value?.phone.trim() ?? '';
    // مندوب مُسند بحسابه: رقمه هو. وإلا رقم المحطة (مندوبها بحسابها).
    final assignedPhone = live.isAssigned ? (live.driverPhone ?? '').trim() : '';
    final driverPhone = assignedPhone.isNotEmpty
        ? assignedPhone
        : stationPhone.isNotEmpty
            ? stationPhone
            : live.driverPhone;

    Future<void> call() async {
      final phone = driverPhone;
      // لا نترك الزر صامتاً: بدون رقم نوجّه للدردشة.
      if (phone == null || phone.isEmpty) {
        showAppSnack(context, 'رقم المندوب غير متوفر، تواصل معه عبر الدردشة.');
        return;
      }
      final uri = Uri(scheme: 'tel', path: phone);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else if (mounted) {
        showAppSnack(context, 'تعذّر فتح الاتصال على هذا الجهاز.',
            type: SnackType.error);
      }
    }

    void chat() => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ChatScreen(
              threadPath: orderThreadPath(live.id),
              // محادثة خاصة بالطلب مع مندوب التوصيل (تختلف عن محادثة
              // المحطة العامة).
              title: customerOrderChatTitle(live),
              role: ChatRole.customer,
              phone: driverPhone,
              trackingOrder: live,
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: AppRadius.card,
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppGradients.avatar,
              image: (live.driverImageUrl ?? '').isNotEmpty
                  ? DecorationImage(
                      image: ResizeImage(NetworkImage(live.driverImageUrl!),
                          width: 160),
                      fit: BoxFit.cover,
                    )
                  : null,
            ),
            alignment: Alignment.center,
            child: (live.driverImageUrl ?? '').isNotEmpty
                ? null
                : hasDriver
                    ? Text(initial,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w700))
                    : const Icon(Icons.local_shipping_rounded,
                        color: Colors.white, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(live.driverName ?? 'مندوب غيث',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 2),
                Text(
                  [
                    if ((live.driverCarType ?? '').isNotEmpty)
                      live.driverCarType!,
                    live.stationName,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary),
                ),
                // لا تقييم هنا: لا نظام لتقييم المندوب، وكان يُعرض تقييم المحطة
                // كأنه تقييم شخص التوصيل.
              ],
            ),
          ),
          const SizedBox(width: 8),
          _RoundAction(
            icon: Icons.chat_bubble_outline_rounded,
            tooltip: 'دردشة مع المندوب',
            onTap: chat,
          ),
          const SizedBox(width: 8),
          _RoundAction(
            icon: Icons.call_rounded,
            tooltip: 'اتصال بالمندوب',
            filled: true,
            onTap: call,
          ),
        ],
      ),
    );
  }

  // ــــ تأكيد الاستلام الإلزامي ــــ

  Future<void> _promptReceipt(Order order) async {
    if (!mounted) return;
    // اختيار إلزامي (لا يُغلق بالسحب أو بالضغط خارجه).
    final received = await confirmAction(
      context,
      title: 'هل استلمت طلبك؟',
      message: 'وصل مندوب التوصيل إلى موقعك. فضلاً أكّد استلامك للطلب.',
      confirmLabel: 'نعم، تم الاستلام',
      cancelLabel: 'لم يصل بعد',
      icon: Icons.inventory_2_outlined,
      accent: AppColors.successInk,
      accentSoft: AppColors.successSoft,
      dismissible: false,
    );
    if (!mounted) return;
    if (received) {
      _confirmReceipt(order);
    } else {
      _notReceived();
    }
  }

  Future<void> _confirmReceipt(Order order) async {
    final ok =
        await ref.read(orderActionsProvider.notifier).confirmDelivery(order.id);
    if (!mounted) return;
    showAppSnack(context, ok
              ? 'تم تأكيد استلامك، شكراً لك'
              : 'تعذّر تأكيد الاستلام، حاول مجدداً');
  }

  void _notReceived() {
    if (!mounted) return;
    showAppSnack(context, 'لم يُؤكَّد الاستلام. سيبقى الخيار متاحاً حتى تؤكّده.');
  }

  Widget _confirmBar(Order order) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: AppShadows.lg,
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _notReceived,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: BorderSide(
                      color: AppColors.danger.withValues(alpha: 0.4),
                      width: 1.5),
                  minimumSize: const Size.fromHeight(54),
                ),
                child: const Text('لم يصل'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: ElevatedButton.icon(
                onPressed: () => _confirmReceipt(order),
                icon: const Icon(Icons.check_circle_rounded),
                label: const Text('تم استلام الطلب'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.successInk,
                  minimumSize: const Size.fromHeight(54),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// زر دائري 44 للدردشة/الاتصال في بطاقة المندوب.
class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: filled ? AppColors.primary : AppColors.surface,
        shape: const CircleBorder(),
        elevation: 0,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 46,
            height: 46,
            child: Icon(icon,
                size: 21,
                color: filled ? Colors.white : AppColors.primaryDark),
          ),
        ),
      ),
    );
  }
}

/// كتلة الوقت المتوقّع: رقم كبير واضح أثناء الطريق، ورسالة الحالة قبلها.
class _EtaBlock extends StatelessWidget {
  const _EtaBlock({
    required this.order,
    required this.etaMin,
    required this.distKm,
    this.rough = false,
    this.stopsBefore = 0,
  });

  final Order order;

  /// null = لا تقدير صادق متاح (لا موقع حيّ بعد، أو توصيلات قبل العميل).
  final int? etaMin;
  final double? distKm;

  /// التقدير بالخط المستقيم لا بمسار الطرق.
  final bool rough;
  final int stopsBefore;

  @override
  Widget build(BuildContext context) {
    final status = order.status;
    final (String eyebrow, String big, String? small) = switch (status) {
      OrderStatus.onTheWay when stopsBefore > 0 => (
          'المندوب في جولة توصيل',
          'قبلك $stopsBefore ${stopsBefore == 1 ? 'توصيلة' : 'توصيلات'}',
          null,
        ),
      OrderStatus.onTheWay when etaMin == null => (
          'الطلب في الطريق',
          'بانتظار موقع المندوب',
          null,
        ),
      OrderStatus.onTheWay => (
          rough ? 'يصلك خلال (تقدير تقريبي)' : 'يصلك خلال',
          '~$etaMin دقيقة',
          distKm == null ? null : 'يبعد ${distKm!.toStringAsFixed(1)} كم',
        ),
      OrderStatus.arrived => ('وصل المندوب', 'عند بابك الآن', null),
      OrderStatus.delivered => ('اكتمل الطلب', 'تم التوصيل', null),
      OrderStatus.cancelled => ('حالة الطلب', 'أُلغي الطلب', null),
      OrderStatus.pending => ('بانتظار قبول المحطة', 'قيد المراجعة', null),
      _ => ('يجري التجهيز', status.label, null),
    };

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(eyebrow,
                  style: const TextStyle(
                      fontSize: 12.5, color: AppColors.textSecondary)),
              const SizedBox(height: 2),
              Text(
                big,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                  color: switch (status) {
                    OrderStatus.delivered => AppColors.success,
                    OrderStatus.cancelled => AppColors.danger,
                    _ => AppColors.navy,
                  },
                ),
              ),
            ],
          ),
        ),
        if (small != null)
          StatusBadge(
            label: small,
            tone: BadgeTone.water,
            icon: Icons.route_rounded,
          ),
      ],
    );
  }
}

class _MapIcon extends StatelessWidget {
  const _MapIcon(
      {required this.icon, required this.color, this.isLarge = false});
  final IconData icon;
  final Color color;
  final bool isLarge;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [
          BoxShadow(
              color: Color(0x400F4C81), blurRadius: 8, offset: Offset(0, 3))
        ],
      ),
      child: Icon(icon, color: Colors.white, size: isLarge ? 24 : 18),
    );
  }
}

class _TrackingStepper extends StatelessWidget {
  const _TrackingStepper({required this.currentStep});
  final int currentStep;

  @override
  Widget build(BuildContext context) {
    final steps = ['تم\nالطلب', 'قيد\nالتجهيز', 'جاهز', 'في\nالطريق', 'تم\nالتوصيل'];
    final icons = [
      Icons.receipt_long,
      Icons.inventory_2_outlined,
      Icons.check_circle_outline,
      Icons.local_shipping_outlined,
      Icons.home_outlined,
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: List.generate(steps.length, (index) {
        final isActive = index <= currentStep;
        final isLast = index == steps.length - 1;
        return Expanded(
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                      child: Container(
                          height: 2,
                          color: index == 0
                              ? Colors.transparent
                              : (isActive
                                  ? AppColors.primary
                                  : AppColors.water100))),
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: isActive ? AppColors.primary : AppColors.water50,
                      border: Border.all(
                          color: isActive ? AppColors.primary : AppColors.water100,
                          width: 2),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(isActive ? Icons.check_rounded : icons[index],
                        size: 15,
                        color:
                            isActive ? Colors.white : AppColors.textSecondary),
                  ),
                  Expanded(
                      child: Container(
                          height: 2,
                          color: isLast
                              ? Colors.transparent
                              : (index < currentStep
                                  ? AppColors.primary
                                  : AppColors.water100))),
                ],
              ),
              const SizedBox(height: 8),
              Text(steps[index],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 10.5,
                      height: 1.3,
                      fontWeight:
                          isActive ? FontWeight.w600 : FontWeight.w400,
                      color:
                          isActive ? AppColors.primary : AppColors.textSecondary)),
            ],
          ),
        );
      }),
    );
  }
}
