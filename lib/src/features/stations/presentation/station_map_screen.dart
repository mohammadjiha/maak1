import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/map/app_map_layers.dart';
import '../../../core/routing/route_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../application/location_providers.dart';
import '../application/station_providers.dart';
import '../domain/station.dart';

/// تعرض موقع المحطة على الخريطة مع خط المسار على الطرق (من داخل التطبيق).
class StationMapScreen extends ConsumerStatefulWidget {
  const StationMapScreen({super.key, required this.station});

  final Station station;

  @override
  ConsumerState<StationMapScreen> createState() => _StationMapScreenState();
}

class _StationMapScreenState extends ConsumerState<StationMapScreen> {
  final _controller = MapController();
  List<LatLng> _route = const [];
  RouteResult? _info;
  bool _loading = true;

  /// آخر نسخة من المحطة: إن نقل صاحبها موقعها والخريطة مفتوحة نعيد رسم
  /// المسار إلى الموقع الجديد.
  Station? _live;
  Station get station => _live ?? widget.station;
  LatLng get _dest => LatLng(station.latitude, station.longitude);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadRoute());
  }

  Future<void> _loadRoute() async {
    final origin = ref.read(userLocationProvider);
    final from = LatLng(origin.lat, origin.lng);
    final result = await ref.read(routeServiceProvider).route(from, _dest);
    if (!mounted) return;
    setState(() {
      _info = result;
      _route = result?.points ?? [from, _dest];
      _loading = false;
    });
    // نُظهر المسار كاملاً بعد رسمه.
    if (_route.length >= 2) {
      _controller.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(_route),
          padding: const EdgeInsets.fromLTRB(40, 120, 40, 160),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(stationProvider(widget.station.id), (_, next) {
      final fresh = next.value;
      if (fresh == null) return;
      final moved = fresh.latitude != station.latitude ||
          fresh.longitude != station.longitude;
      setState(() => _live = fresh);
      if (moved && fresh.hasLocation) _loadRoute();
    });
    if (!station.hasLocation) {
      return Scaffold(
        appBar: AppBar(title: const Text('موقع المحطة'), centerTitle: true),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.location_off, size: 56, color: AppColors.textTertiary),
                SizedBox(height: 12),
                Text('لم يحدّد صاحب المحطة موقعها بعد',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      );
    }

    final origin = ref.watch(userLocationProvider);
    final me = LatLng(origin.lat, origin.lng);

    return Scaffold(
      appBar: AppBar(title: const Text('موقع المحطة'), centerTitle: true),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _controller,
            options: MapOptions(initialCenter: _dest, initialZoom: 14),
            children: [
              const AppTileLayer(),
              if (_route.length >= 2)
                PolylineLayer(
                  polylines: [
                    Polyline(
                        points: _route,
                        strokeWidth: 5,
                        color: AppColors.primary),
                  ],
                ),
              MarkerLayer(markers: [
                // موقعي
                Marker(
                  point: me,
                  width: 26,
                  height: 26,
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                    ),
                  ),
                ),
                // المحطة (ثابتة)
                Marker(
                  point: _dest,
                  width: 48,
                  height: 48,
                  alignment: Alignment.topCenter,
                  child: const Icon(Icons.location_on,
                      color: AppColors.navy, size: 44),
                ),
              ]),
              const AppMapAttribution(),
            ],
          ),
          // بطاقة معلومات المحطة أعلى الخريطة.
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [
                  BoxShadow(color: Color(0x1A0F4C81), blurRadius: 10),
                ],
              ),
              child: Row(
                children: [
                  const Icon(Icons.water_drop, color: AppColors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('محطة ${station.name}',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: AppColors.navy)),
                        if (station.fullAddress.isNotEmpty)
                          Text(station.fullAddress,
                              style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 12)),
                      ],
                    ),
                  ),
                  if (_loading)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else if (_info != null)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('${_info!.distanceKm.toStringAsFixed(1)} كم',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary)),
                        Text('${_info!.durationMin.round()} دقيقة',
                            style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.textSecondary)),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 50,
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _route.length >= 2
                    ? () => _controller.fitCamera(
                          CameraFit.bounds(
                            bounds: LatLngBounds.fromPoints(_route),
                            padding:
                                const EdgeInsets.fromLTRB(40, 120, 40, 160),
                          ),
                        )
                    : null,
                icon: const Icon(Icons.route, color: Colors.white),
                label: const Text('عرض المسار كاملاً',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () => _openExternal(context),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('فتح في تطبيق الخرائط (اختياري)'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openExternal(BuildContext context) async {
    final p = _dest;
    final geo = Uri.parse(
        'geo:${p.latitude},${p.longitude}?q=${p.latitude},${p.longitude}(${Uri.encodeComponent(station.name)})');
    final web = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=${p.latitude},${p.longitude}');
    if (await canLaunchUrl(geo)) {
      await launchUrl(geo, mode: LaunchMode.externalApplication);
    } else if (await canLaunchUrl(web)) {
      await launchUrl(web, mode: LaunchMode.externalApplication);
    } else if (context.mounted) {
      showAppSnack(context, 'تعذّر فتح تطبيق الخرائط', type: SnackType.error);
    }
  }
}
