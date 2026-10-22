import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/map/app_map_layers.dart';
import '../../../../core/routing/route_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/station.dart';

/// خريطة المحطات.
///
/// بلاطات CartoDB Positron: بيانات OpenStreetMap بستايل فاتح هادئ يطابق
/// التصميم، بلا مفتاح API. الإسناد إلزامي بترخيص OSM و Carto.
class StationsMap extends ConsumerStatefulWidget {
  const StationsMap({
    super.key,
    required this.stations,
    required this.center,
    this.onStationTap,
    this.onLocateMe,
  });

  final List<Station> stations;
  final ({double lat, double lng}) center;
  final ValueChanged<Station>? onStationTap;
  final VoidCallback? onLocateMe;

  @override
  ConsumerState<StationsMap> createState() => _StationsMapState();
}

class _StationsMapState extends ConsumerState<StationsMap> {
  final _controller = MapController();
  Station? _selected;

  /// مسار الطرق من موقع المستخدم إلى المحطة المختارة (OSRM، من داخل التطبيق).
  List<LatLng> _route = const [];
  RouteResult? _routeInfo;
  int _routeReq = 0; // لتجاهل النتائج المتأخّرة عند تغيير الاختيار بسرعة.

  LatLng get _center => LatLng(widget.center.lat, widget.center.lng);

  /// يختار المحطة ويجلب خط الطريق إليها.
  Future<void> _selectStation(Station station) async {
    setState(() {
      _selected = station;
      _route = const [];
      _routeInfo = null;
    });
    final myReq = ++_routeReq;
    final result = await ref.read(routeServiceProvider).route(
          _center,
          LatLng(station.latitude, station.longitude),
        );
    if (!mounted || myReq != _routeReq) return;
    setState(() {
      _routeInfo = result;
      _route = result?.points ??
          [_center, LatLng(station.latitude, station.longitude)];
    });
  }

  void _clearSelection() {
    setState(() {
      _selected = null;
      _route = const [];
      _routeInfo = null;
    });
  }

  void _zoom(double delta) {
    _controller.move(_controller.camera.center, _controller.camera.zoom + delta);
  }

  /// يصغّر/يحرّك الكاميرا لتشمل كل المحطات المعروضة دفعة واحدة.
  void _fitAll() {
    final points = [
      _center,
      for (final s in widget.stations) LatLng(s.latitude, s.longitude),
    ];
    if (points.length < 2) {
      _controller.move(_center, 12);
      return;
    }
    _controller.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(points),
        padding: const EdgeInsets.all(60),
      ),
    );
  }

  @override
  void didUpdateWidget(StationsMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    // تحرّك الكاميرا مع تحديث الموقع الحيّ.
    if (oldWidget.center != widget.center) {
      _controller.move(_center, _controller.camera.zoom);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        FlutterMap(
          mapController: _controller,
          options: MapOptions(
            initialCenter: _center,
            initialZoom: 13,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
            // الضغط على أي مكان فارغ يُخفي بطاقة المحطة والمسار.
            onTap: (_, _) => _clearSelection(),
          ),
          children: [
            const AppTileLayer(),
            // خط الطريق إلى المحطة المختارة (يتبع الطرق فعلياً).
            if (_route.length >= 2)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: _route,
                    strokeWidth: 5,
                    color: AppColors.primary,
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                Marker(
                  point: _center,
                  width: 28,
                  height: 28,
                  child: const _UserDot(),
                ),
                for (final station in widget.stations)
                  Marker(
                    point: LatLng(station.latitude, station.longitude),
                    width: 40,
                    height: 48,
                    alignment: Alignment.topCenter,
                    child: GestureDetector(
                      onTap: () => _selectStation(station),
                      child: _StationPin(
                        isOpen: station.isOpenNow,
                        selected: _selected?.id == station.id,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
        // بطاقة ملخّص المحطة عند الضغط على دبوسها (أعلى الخريطة كي لا تغطّيها
        // ورقة القائمة السفلية القابلة للسحب).
        if (_selected != null)
          Positioned(
            left: 64,
            right: 12,
            top: 12,
            child: _StationPreviewCard(
              station: _selected!,
              distanceKm:
                  _selected!.distanceKmFrom(widget.center.lat, widget.center.lng),
              route: _routeInfo,
              onEnter: () => widget.onStationTap?.call(_selected!),
              onClose: _clearSelection,
            ),
          ),
        // الإسناد شرط في الترخيص. نضعه تحت أزرار الخريطة لأن أسفلها تغطّيه
        // ورقة قائمة المحطات القابلة للسحب.
        const Positioned.fill(
          child: AppMapAttribution(
            alignment: Alignment.topLeft,
            padding: EdgeInsets.only(top: 220, left: 12),
          ),
        ),
        Positioned(
          top: 12,
          left: 12,
          child: Column(
            children: [
              _MapButton(
                icon: Icons.my_location,
                tooltip: 'موقعي',
                onTap: () {
                  widget.onLocateMe?.call();
                  _controller.move(_center, 14);
                },
              ),
              const SizedBox(height: 10),
              _MapButton(
                icon: Icons.zoom_out_map,
                tooltip: 'عرض كل المحطات',
                onTap: _fitAll,
              ),
              const SizedBox(height: 10),
              _MapButton(
                icon: Icons.add,
                tooltip: 'تكبير',
                onTap: () => _zoom(1),
              ),
              _MapButton(
                icon: Icons.remove,
                tooltip: 'تصغير',
                onTap: () => _zoom(-1),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StationPin extends StatelessWidget {
  const _StationPin({required this.isOpen, this.selected = false});

  final bool isOpen;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Icon(
      Icons.location_on,
      size: selected ? 52 : 40,
      color: selected
          ? AppColors.primary
          : (isOpen ? AppColors.navy : AppColors.textSecondary),
    );
  }
}

/// بطاقة ملخّص المحطة تظهر أسفل الخريطة عند الضغط على دبوسها.
class _StationPreviewCard extends StatelessWidget {
  const _StationPreviewCard({
    required this.station,
    required this.distanceKm,
    required this.route,
    required this.onEnter,
    required this.onClose,
  });

  final Station station;
  final double distanceKm;
  final RouteResult? route;
  final VoidCallback onEnter;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.water_drop, color: AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          station.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                      ),
                      GestureDetector(
                        onTap: onClose,
                        child: const Icon(Icons.close,
                            size: 18, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  // سطر المعلومات قابل للانكماش حتى لا يفيض على الشاشات الصغيرة.
                  Row(
                    children: [
                      const Icon(Icons.star, size: 14, color: Colors.amber),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                            '${station.rating.toStringAsFixed(1)} (${station.ratingCount})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 12, color: AppColors.textSecondary)),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.route,
                          size: 14, color: AppColors.textSecondary),
                      const SizedBox(width: 3),
                      Flexible(
                        flex: 2,
                        child: Text(
                            route != null
                                ? '${route!.distanceKm.toStringAsFixed(1)} كم · ${route!.durationMin.round()} د'
                                : '${distanceKm.toStringAsFixed(1)} كم',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 12, color: AppColors.textSecondary)),
                      ),
                      const SizedBox(width: 8),
                      Text(station.isOpenNow ? 'مفتوحة' : 'مغلقة',
                          maxLines: 1,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: station.isOpenNow
                                  ? Colors.green
                                  : AppColors.textSecondary)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // أيقونة الدخول للمحطة.
            Material(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                onTap: onEnter,
                borderRadius: BorderRadius.circular(12),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('دخول',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 13)),
                      SizedBox(width: 4),
                      Icon(Icons.arrow_back_ios_new,
                          color: Colors.white, size: 13),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UserDot extends StatelessWidget {
  const _UserDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.primary,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.4),
            blurRadius: 8,
          ),
        ],
      ),
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        elevation: 2,
        child: IconButton(
          onPressed: onTap,
          tooltip: tooltip,
          iconSize: 20,
          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
          icon: Icon(icon, color: AppColors.textPrimary),
        ),
      ),
    );
  }
}
