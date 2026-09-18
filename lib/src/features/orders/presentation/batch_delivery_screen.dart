import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/device/device_id.dart';
import '../../../core/location/location_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../../reports/application/reports_providers.dart';
import '../application/order_providers.dart';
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
  LatLng? _myPos;
  bool _sharing = false;
  bool _started = false;

  late List<String> _ids; // الترتيب اليدوي الحيّ.
  final Set<String> _locked = {}; // الطلبات المحجوزة لهذا الجهاز.

  @override
  void initState() {
    super.initState();
    _ids = [...widget.orderIds];
    WidgetsBinding.instance.addPostFrameCallback((_) => _startTrip());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _releaseAll();
    _map.dispose();
    super.dispose();
  }

  List<Order> _liveOrders() {
    final all = ref.read(stationOrdersProvider).value ?? const <Order>[];
    final byId = {for (final o in all) o.id: o};
    return [
      for (final id in _ids)
        if (byId[id] != null) byId[id]!
    ];
  }

  /// حجز كل الطلبات، وإخراج الجاهزة منها للتوصيل، ثم بدء بثّ الموقع.
  Future<void> _startTrip() async {
    final repo = ref.read(orderRepositoryProvider);
    final deviceId = ref.read(deviceIdProvider);
    final actions = ref.read(orderActionsProvider.notifier);

    for (final o in _liveOrders()) {
      final ok = await repo.claimDelivery(o.id, deviceId);
      if (ok) _locked.add(o.id);
      if (o.status == OrderStatus.ready) {
        await actions.dispatch(o.id); // → في الطريق
      }
    }
    if (!mounted) return;
    setState(() => _started = true);
    _startSharing();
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
    _sub = Geolocator.getPositionStream(locationSettings: _locationSettings())
        .listen((pos) {
      _myPos = LatLng(pos.latitude, pos.longitude);
      final repo = ref.read(orderRepositoryProvider);
      // نكتب الموقع إلى كل طلب لا يزال «في الطريق» ضمن الجولة.
      for (final o in _liveOrders()) {
        if (o.status == OrderStatus.onTheWay && _locked.contains(o.id)) {
          repo.updateDriverLocation(o.id, pos.latitude, pos.longitude);
        }
      }
      if (mounted) setState(() {});
    });
  }

  LocationSettings _locationSettings() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'غيث — جولة توصيل',
          notificationText: 'يتم بثّ موقعك لعملاء الجولة أثناء التوصيل',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
        allowBackgroundLocationUpdates: true,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
      );
    }
    return const LocationSettings(
        accuracy: LocationAccuracy.high, distanceFilter: 10);
  }

  void _releaseAll() {
    final repo = ref.read(orderRepositoryProvider);
    final deviceId = ref.read(deviceIdProvider);
    for (final id in _locked) {
      repo.releaseDelivery(id, deviceId);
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

  @override
  Widget build(BuildContext context) {
    final orders = _liveOrders();
    final active = orders
        .where((o) => o.status == OrderStatus.onTheWay)
        .toList();
    final driver = _myPos ??
        (orders.isNotEmpty ? _customerOf(orders.first) : const LatLng(31.95, 35.92));

    // ينتهي عند عدم بقاء أي طلب نشط.
    if (_started && active.isEmpty && orders.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && Navigator.of(context).canPop()) {
          _sub?.cancel();
          _releaseAll();
          Navigator.of(context).pop();
          showAppSnack(context, 'انتهت الجولة ✅', type: SnackType.success);
        }
      });
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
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
                TileLayer(
                  urlTemplate:
                      'https://basemaps.cartocdn.com/light_all/{z}/{x}/{y}{r}.png',
                  retinaMode: RetinaMode.isHighDensity(context),
                  userAgentPackageName: 'com.maak.maak',
                ),
                MarkerLayer(markers: [
                  Marker(
                    point: driver,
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
                          color: orders[i].status == OrderStatus.onTheWay
                              ? AppColors.navy
                              : Colors.green,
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
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 10)],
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
                              color: _sharing ? Colors.green : Colors.grey,
                              shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 6),
                        Text(_sharing ? 'يُبثّ موقعك للعملاء' : 'الموقع متوقّف',
                            style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary)),
                        const Spacer(),
                        const Text('اسحب لإعادة الترتيب',
                            style: TextStyle(
                                fontSize: 11, color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ReorderableListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: orders.length,
                      onReorder: (oldI, newI) {
                        setState(() {
                          if (newI > oldI) newI -= 1;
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

  Widget _stopTile(Order o, int i) {
    final done = o.status != OrderStatus.onTheWay;
    return Container(
      key: ValueKey(o.id),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: done ? Colors.green.withValues(alpha: 0.06) : AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: done ? Colors.green.shade200 : AppColors.border),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: done ? Colors.green : AppColors.navy,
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
                Text(o.addressSummary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.textSecondary, fontSize: 12)),
              ],
            ),
          ),
          if (done)
            Text(o.status.label,
                style: const TextStyle(
                    color: Colors.green,
                    fontSize: 12,
                    fontWeight: FontWeight.bold))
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
