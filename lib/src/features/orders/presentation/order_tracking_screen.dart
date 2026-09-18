import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/routing/route_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../../chat/application/chat_providers.dart';
import '../../chat/domain/chat_message.dart';
import '../application/order_providers.dart';
import '../domain/order.dart';
import 'chat_screen.dart';

/// تتبّع حقيقي: يقرأ موقع السائق لحظياً من وثيقة الطلب في Firestore ويعرضه
/// على الخريطة مع مسافة ووقت وصول محسوبين، بلا أي محاكاة.
class OrderTrackingScreen extends ConsumerStatefulWidget {
  const OrderTrackingScreen({super.key, required this.order});

  final Order order;

  @override
  ConsumerState<OrderTrackingScreen> createState() =>
      _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends ConsumerState<OrderTrackingScreen> {
  final _map = MapController();
  bool _promptedForArrival = false;
  bool _fittedOnce = false;

  // مسار الطرق الحقيقي من OSRM.
  List<LatLng> _route = const [];
  LatLng? _routedFrom;
  double? _routeDistKm;
  int? _routeEtaMin;
  bool _routing = false;

  /// يعيد جلب المسار عندما يتحرّك السائق مسافة معتبرة، فيتبع الطرق فعلاً.
  Future<void> _maybeUpdateRoute(LatLng driver, LatLng customer) async {
    if (_routing) return;
    const d = Distance();
    // نقطتان متطابقتان تقريباً: لا مسار.
    if (d.as(LengthUnit.Meter, driver, customer) < 50) return;
    if (_route.isNotEmpty && _routedFrom != null) {
      if (d.as(LengthUnit.Meter, _routedFrom!, driver) < 30) return;
    }
    _routing = true;
    final result = await ref.read(routeServiceProvider).route(driver, customer);
    _routing = false;
    if (!mounted || result == null || result.points.isEmpty) return;
    setState(() {
      _route = result.points;
      _routedFrom = driver;
      _routeDistKm = result.distanceKm;
      _routeEtaMin = result.durationMin.ceil().clamp(1, 999);
    });
  }

  LatLng get _customer =>
      LatLng(widget.order.latitude ?? 31.9539, widget.order.longitude ?? 35.9106);

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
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
    final live =
        ref.watch(orderStreamProvider(widget.order.id)).value ?? widget.order;

    final customer = _customer;
    final station = LatLng(
        live.stationLat ?? 31.96, live.stationLng ?? 35.92);
    final hasDriver = live.driverLat != null && live.driverLng != null;
    final driver =
        hasDriver ? LatLng(live.driverLat!, live.driverLng!) : station;

    final arrived = live.status == OrderStatus.arrived;
    final delivered = live.status == OrderStatus.delivered;
    final currentStep = live.status.stepIndex;

    const distance = Distance();
    final distKm = distance.as(LengthUnit.Kilometer, driver, customer);
    final etaMin = (distKm / 30 * 60).ceil().clamp(1, 999);

    // نجلب مسار الطرق الحقيقي طالما الطلب جارٍ (قبل الطريق وأثناءه).
    if (live.status.isOpen) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _maybeUpdateRoute(driver, customer));
    }
    final showDistKm = _routeDistKm ?? distKm;
    final showEtaMin = _routeEtaMin ?? etaMin;
    final routePoints = _route.isNotEmpty ? _route : [driver, customer];

    // ملاءمة الكاميرا مرة واحدة، ثم يترك التحكم للمستخدم.
    if (!_fittedOnce) {
      _fittedOnce = true;
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _fit([customer, station, driver]));
    }

    // تأكيد الاستلام الإلزامي عند الوصول الفعلي.
    if (arrived && !_promptedForArrival) {
      _promptedForArrival = true;
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _promptReceipt(live));
    }
    if (!arrived) _promptedForArrival = false;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('تتبع الطلب'), centerTitle: true),
      bottomNavigationBar: arrived ? _confirmBar(live) : null,
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(initialCenter: driver, initialZoom: 13),
            children: [
              TileLayer(
                urlTemplate:
                    'https://basemaps.cartocdn.com/light_all/{z}/{x}/{y}{r}.png',
                retinaMode: RetinaMode.isHighDensity(context),
                userAgentPackageName: 'com.maak.maak',
              ),
              PolylineLayer(polylines: [
                Polyline(
                    points: routePoints,
                    color: AppColors.primary,
                    strokeWidth: 5),
              ]),
              MarkerLayer(markers: [
                Marker(
                    point: station,
                    width: 36,
                    height: 36,
                    child: const _MapIcon(
                        icon: Icons.water_drop, color: AppColors.primaryDark)),
                Marker(
                    point: customer,
                    width: 36,
                    height: 36,
                    child: const _MapIcon(
                        icon: Icons.home, color: AppColors.navy)),
                // مركبة التوصيل تظهر فقط أثناء «في الطريق» أو عند الوصول —
                // لا قبل الانطلاق ولا بعد التسليم.
                if (live.status == OrderStatus.onTheWay || arrived)
                  Marker(
                      point: driver,
                      width: 48,
                      height: 48,
                      child: const _MapIcon(
                          icon: Icons.local_shipping,
                          color: AppColors.primary,
                          isLarge: true)),
              ]),
            ],
          ),

          // شارة الحالة أعلى الخريطة.
          Positioned(
            top: 16,
            left: 16,
            right: 16,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: const [
                  BoxShadow(color: Colors.black12, blurRadius: 10),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      delivered
                          ? 'تم التسليم'
                          : arrived
                              ? 'تم الوصول'
                              : live.status.label,
                      style: const TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.bold,
                          fontSize: 13),
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(live.displayNumber,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary)),
                      const SizedBox(height: 4),
                      Text(
                        delivered
                            ? 'تم تسليم الطلب'
                            : arrived
                                ? 'وصل المندوب — أكّد الاستلام'
                                : live.status == OrderStatus.onTheWay
                                    ? 'يبعد ${showDistKm.toStringAsFixed(1)} كم • ~$showEtaMin دقيقة'
                                    : 'يجري تجهيز طلبك',
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          DraggableScrollableSheet(
            initialChildSize: 0.42,
            minChildSize: 0.25,
            maxChildSize: 0.7,
            builder: (context, scrollController) {
              return Container(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                  boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 10)],
                ),
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.all(20),
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 20),
                        decoration: BoxDecoration(
                            color: Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                    const Text('حالة الطلب',
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary)),
                    const SizedBox(height: 16),
                    _TrackingStepper(currentStep: currentStep),
                    const SizedBox(height: 24),
                    _driverCard(live),
                    const SizedBox(height: 16),
                    Theme(
                      data: Theme.of(context)
                          .copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        title: const Text('تفاصيل الطلب',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 14)),
                        subtitle: Text(
                            '${live.itemCount} قطع • الإجمالي ${live.total.toStringAsFixed(2)} د.أ'),
                        collapsedBackgroundColor: AppColors.background,
                        backgroundColor: AppColors.background,
                        collapsedShape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        childrenPadding: const EdgeInsets.all(16),
                        children: live.items
                            .map((item) => Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text('${item.quantity}x ${item.name}'),
                                      Text(
                                          '${item.total.toStringAsFixed(2)} د.أ'),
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

          Positioned(
            right: 16,
            bottom: MediaQuery.of(context).size.height * 0.42 + 16,
            child: FloatingActionButton(
              mini: true,
              backgroundColor: Colors.white,
              onPressed: () => _fit([customer, station, driver]),
              child: const Icon(Icons.my_location, color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _driverCard(Order live) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          Row(
            children: [
              const CircleAvatar(
                radius: 24,
                backgroundColor: AppColors.border,
                child: Icon(Icons.person, color: AppColors.textSecondary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(live.driverName ?? 'مندوب Ma\'ak',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(live.stationName,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textSecondary)),
                    if ((live.driverCarType ?? '').isNotEmpty)
                      Text(live.driverCarType!,
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ChatScreen(
                        threadPath: orderThreadPath(live.id),
                        // محادثة خاصة بالطلب مع مندوب التوصيل (تختلف عن محادثة
                        // المحطة العامة).
                        title: 'مندوب التوصيل',
                        role: ChatRole.customer,
                        phone: live.driverPhone,
                        trackingOrder: live,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.chat_bubble_outline,
                      color: AppColors.primaryDark),
                  label: const Text('دردشة',
                      style: TextStyle(color: AppColors.primaryDark)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () async {
                    final phone = live.driverPhone;
                    if (phone != null && phone.isNotEmpty) {
                      final uri = Uri(scheme: 'tel', path: phone);
                      if (await canLaunchUrl(uri)) await launchUrl(uri);
                    }
                  },
                  icon: const Icon(Icons.call, color: Colors.white),
                  label:
                      const Text('اتصال', style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ــــ تأكيد الاستلام الإلزامي ــــ

  Future<void> _promptReceipt(Order order) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('هل استلمت طلبك؟'),
          content: const Text(
              'وصل مندوب التوصيل إلى موقعك. فضلاً أكّد استلامك للطلب.'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _notReceived();
              },
              child: const Text('لم يصل بعد'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _confirmReceipt(order);
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade600,
                  foregroundColor: Colors.white),
              child: const Text('نعم، تم الاستلام'),
            ),
          ],
        ),
      ),
    );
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
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _notReceived,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red.shade600,
                side: BorderSide(color: Colors.red.shade300),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('لم يصل'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: ElevatedButton.icon(
              onPressed: () => _confirmReceipt(order),
              icon: const Icon(Icons.check_circle, color: Colors.white),
              label: const Text('تم استلام الطلب',
                  style: TextStyle(color: Colors.white)),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green.shade600,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ],
      ),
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
          BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2))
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
                                  : AppColors.border))),
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: isActive ? AppColors.primary : Colors.white,
                      border: Border.all(
                          color: isActive ? AppColors.primary : AppColors.border,
                          width: 2),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(isActive ? Icons.check : icons[index],
                        size: 14,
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
                                  : AppColors.border))),
                ],
              ),
              const SizedBox(height: 8),
              Text(steps[index],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 10,
                      fontWeight:
                          isActive ? FontWeight.bold : FontWeight.normal,
                      color:
                          isActive ? AppColors.primary : AppColors.textSecondary)),
            ],
          ),
        );
      }),
    );
  }
}
