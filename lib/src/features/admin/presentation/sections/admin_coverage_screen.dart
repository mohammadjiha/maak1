import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/map/app_map_layers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/ui/ds.dart';
import '../../../stations/domain/station.dart';
import '../../application/admin_providers.dart';
import '../admin_nav.dart';
import 'admin_dashboard_screen.dart';
import 'admin_stations_screen.dart';

Color _colorOf(Station s) => s.blocked
    ? AppColors.danger
    : s.isVerified
        ? AppColors.primary
        : AppColors.warning;

/// خريطة كل المحطات بلون حالتها.
class AdminCoverageScreen extends ConsumerStatefulWidget {
  const AdminCoverageScreen({super.key});

  @override
  ConsumerState<AdminCoverageScreen> createState() =>
      _AdminCoverageScreenState();
}

class _AdminCoverageScreenState extends ConsumerState<AdminCoverageScreen> {
  final _map = MapController();
  bool _fitted = false;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  void _fit(List<Station> located) {
    if (located.length < 2) return;
    _map.fitCamera(CameraFit.bounds(
      bounds: LatLngBounds.fromPoints(
          [for (final s in located) LatLng(s.latitude, s.longitude)]),
      padding: const EdgeInsets.all(50),
      maxZoom: 13,
    ));
  }

  void _showStation(Station s) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AdminStationTile(station: s),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  pushAdmin(context, AdminStationDetailScreen(stationId: s.id));
                },
                child: const Text('فتح تفاصيل المحطة'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stations = ref.watch(adminStationsProvider).value ?? const <Station>[];
    final located = stations.where((s) => s.hasLocation).toList();
    final cities = {
      for (final s in stations)
        if (s.city.isNotEmpty) s.city,
    };

    if (!_fitted && located.length >= 2) {
      _fitted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fit(located);
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('مناطق التغطية'),
        actions: [
          IconButton(
            tooltip: 'عرض كل المحطات',
            icon: const Icon(Icons.zoom_out_map_rounded),
            onPressed: () => _fit(located),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Row(children: [
              Expanded(
                child: _MiniStat(
                    value: '${located.length}', label: 'على الخريطة'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MiniStat(
                    value:
                        '${located.where((s) => s.isVerified && !s.blocked).length}',
                    label: 'موثّقة'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MiniStat(value: '${cities.length}', label: 'مدن مغطّاة'),
              ),
            ]),
          ),
          Expanded(
            child: FlutterMap(
              mapController: _map,
              options: const MapOptions(
                initialCenter: LatLng(31.95, 35.91),
                initialZoom: 7,
              ),
              children: [
                const AppTileLayer(),
                MarkerLayer(markers: [
                  for (final s in located)
                    Marker(
                      point: LatLng(s.latitude, s.longitude),
                      width: 30,
                      height: 30,
                      child: GestureDetector(
                        onTap: () => _showStation(s),
                        child: Container(
                          decoration: BoxDecoration(
                            color: _colorOf(s),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                            boxShadow: const [
                              BoxShadow(
                                  color: Color(0x400F4C81),
                                  blurRadius: 6,
                                  offset: Offset(0, 2)),
                            ],
                          ),
                          child: const Icon(Icons.water_drop_rounded,
                              color: Colors.white, size: 14),
                        ),
                      ),
                    ),
                ]),
                const AppMapAttribution(),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: const [
                  StatusBadge(label: 'موثّقة', tone: BadgeTone.water, dot: true),
                  StatusBadge(
                      label: 'قيد المراجعة', tone: BadgeTone.warning, dot: true),
                  StatusBadge(label: 'محظورة', tone: BadgeTone.danger, dot: true),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      child: Column(children: [
        Text(value,
            style: const TextStyle(
                fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.navy)),
        Text(label,
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
      ]),
    );
  }
}
