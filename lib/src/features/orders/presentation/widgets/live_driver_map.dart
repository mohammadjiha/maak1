import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/map/app_map_layers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../application/live_location.dart';
import '../../application/order_providers.dart';
import '../../domain/order.dart';

/// خريطة حيّة لموقع مركبة التوصيل عند المحطة: تتابع وثيقة الطلب لحظياً
/// (مستمع Firestore، لا استعلام دوري) وتحرّك المركبة بسلاسة بين التحديثات،
/// مقدّرةً موضعها الآن بسرعتها واتجاهها. تظهر فقط والطلب «في الطريق» أو
/// «وصل»، فلا مستمع إضافي خارج نافذة التوصيل.
class LiveDriverMap extends ConsumerStatefulWidget {
  const LiveDriverMap({super.key, required this.order});

  final Order order;

  @override
  ConsumerState<LiveDriverMap> createState() => _LiveDriverMapState();
}

class _LiveDriverMapState extends ConsumerState<LiveDriverMap>
    with SingleTickerProviderStateMixin {
  final _map = MapController();
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  )..addListener(_onTick);

  bool _mapReady = false;
  bool _follow = true;
  LatLng? _from;
  LatLng? _to;
  LatLng? _lastFix;
  DateTime? _lastFixAt;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    // يُبقي «آخر تحديث منذ…» صحيحاً.
    _clock = Timer.periodic(
      const Duration(seconds: 15),
      (_) => mounted ? setState(() {}) : null,
    );
  }

  @override
  void dispose() {
    _clock?.cancel();
    _anim.dispose();
    _map.dispose();
    super.dispose();
  }

  LatLng? get _shown {
    final from = _from, to = _to;
    if (from == null || to == null) return to;
    final t = _anim.value;
    return LatLng(
      from.latitude + (to.latitude - from.latitude) * t,
      from.longitude + (to.longitude - from.longitude) * t,
    );
  }

  void _onTick() {
    if (!mounted) return;
    final p = _shown;
    if (_follow && _mapReady && p != null) _map.move(p, _map.camera.zoom);
    setState(() {});
  }

  void _onFix(LatLng raw, double? speed, double? heading) {
    if (raw == _lastFix) return;
    _lastFix = raw;
    final now = DateTime.now();
    final gapMs = _lastFixAt == null
        ? 1000
        : now.difference(_lastFixAt!).inMilliseconds.clamp(500, 4000);
    _lastFixAt = now;
    final target = LiveLocationPolicy.projectAhead(
      raw,
      speed: speed,
      heading: heading,
      seconds: gapMs / 1000,
    );
    _from = _shown ?? raw;
    _to = target;
    _anim.duration = Duration(milliseconds: gapMs);
    _anim.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final live =
        ref.watch(orderStreamProvider(widget.order.id)).value ?? widget.order;
    final visible =
        live.status == OrderStatus.onTheWay ||
        live.status == OrderStatus.arrived;
    if (!visible) return const SizedBox.shrink();

    final hasDriver = live.driverLat != null && live.driverLng != null;
    if (hasDriver) {
      final raw = LatLng(live.driverLat!, live.driverLng!);
      if (raw != _lastFix) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _onFix(raw, live.driverSpeed, live.driverHeading);
        });
      }
    }
    final customer = live.latitude != null && live.longitude != null
        ? LatLng(live.latitude!, live.longitude!)
        : null;
    final station = live.stationLat != null && live.stationLng != null
        ? LatLng(live.stationLat!, live.stationLng!)
        : null;
    final driver =
        _shown ?? (hasDriver ? LatLng(live.driverLat!, live.driverLng!) : null);
    final center = driver ?? customer ?? station;
    if (center == null) return const SizedBox.shrink();

    final at = live.driverLocationAt;
    final ageSec = at == null ? null : DateTime.now().difference(at).inSeconds;
    final stale = ageSec != null && ageSec > 120;
    final updated = ageSec == null
        ? 'بانتظار أول موقع من المندوب…'
        : ageSec < 60
        ? 'مباشر — آخر تحديث الآن'
        : 'آخر تحديث منذ ${ageSec ~/ 60} د';

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: ClipRRect(
        borderRadius: AppRadius.card,
        child: SizedBox(
          height: 220,
          child: Stack(
            children: [
              FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: center,
                  initialZoom: 15,
                  onMapReady: () => _mapReady = true,
                  // سحب الخريطة يوقف اللحاق بالمركبة؛ الزر يعيده.
                  onPositionChanged: (_, hasGesture) {
                    if (hasGesture && _follow) setState(() => _follow = false);
                  },
                ),
                children: [
                  const AppTileLayer(),
                  MarkerLayer(
                    markers: [
                      if (station != null)
                        Marker(
                          point: station,
                          width: 36,
                          height: 36,
                          child: const Icon(
                            Icons.local_gas_station,
                            color: AppColors.navy,
                            size: 30,
                          ),
                        ),
                      if (customer != null)
                        Marker(
                          point: customer,
                          width: 36,
                          height: 36,
                          child: const Icon(
                            Icons.home,
                            color: AppColors.navy,
                            size: 30,
                          ),
                        ),
                      if (driver != null)
                        Marker(
                          point: driver,
                          width: 44,
                          height: 44,
                          child: const Icon(
                            Icons.local_shipping,
                            color: AppColors.primary,
                            size: 38,
                          ),
                        ),
                    ],
                  ),
                  const AppMapAttribution(),
                ],
              ),
              PositionedDirectional(
                top: 8,
                start: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: stale ? AppColors.warningSoft : AppColors.surface,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        stale ? Icons.signal_wifi_off : Icons.circle,
                        size: stale ? 14 : 9,
                        color: stale ? AppColors.warning : AppColors.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        stale ? 'إشارة المندوب منقطعة — $updated' : updated,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (!_follow && driver != null)
                PositionedDirectional(
                  bottom: 8,
                  end: 8,
                  child: FloatingActionButton.small(
                    heroTag: null,
                    tooltip: 'تتبّع المركبة',
                    onPressed: () {
                      setState(() => _follow = true);
                      if (_mapReady) _map.move(driver, _map.camera.zoom);
                    },
                    child: const Icon(Icons.my_location),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
