import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/station.dart';

/// خريطة المحطات.
///
/// بلاطات CartoDB Positron: بيانات OpenStreetMap بستايل فاتح هادئ يطابق
/// التصميم، بلا مفتاح API. الإسناد إلزامي بترخيص OSM و Carto.
class StationsMap extends StatefulWidget {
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
  State<StationsMap> createState() => _StationsMapState();
}

class _StationsMapState extends State<StationsMap> {
  final _controller = MapController();

  LatLng get _center => LatLng(widget.center.lat, widget.center.lng);

  void _zoom(double delta) {
    _controller.move(_controller.camera.center, _controller.camera.zoom + delta);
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
          ),
          children: [
            TileLayer(
              urlTemplate:
                  'https://basemaps.cartocdn.com/light_all/{z}/{x}/{y}{r}.png',
              retinaMode: RetinaMode.isHighDensity(context),
              userAgentPackageName: 'com.maak.maak',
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
                      onTap: () => widget.onStationTap?.call(station),
                      child: _StationPin(isOpen: station.isOpen),
                    ),
                  ),
              ],
            ),
          ],
        ),
        // الإسناد شرط في ترخيص OpenStreetMap و Carto.
        Positioned(
          bottom: 6,
          left: 8,
          child: const _Attribution(),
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

class _Attribution extends StatelessWidget {
  const _Attribution();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white70,
        borderRadius: BorderRadius.circular(4),
      ),
      child: const Text(
        '© OpenStreetMap · CARTO',
        style: TextStyle(fontSize: 9, color: AppColors.textSecondary),
      ),
    );
  }
}

class _StationPin extends StatelessWidget {
  const _StationPin({required this.isOpen});

  final bool isOpen;

  @override
  Widget build(BuildContext context) {
    return Icon(
      Icons.location_on,
      size: 40,
      color: isOpen ? AppColors.navy : AppColors.textSecondary,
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
