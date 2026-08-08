import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../domain/station.dart';

/// تعرض موقع المحطة على الخريطة مع إمكانية فتح الاتجاهات في تطبيق الخرائط.
class StationMapScreen extends StatelessWidget {
  const StationMapScreen({super.key, required this.station});

  final Station station;

  @override
  Widget build(BuildContext context) {
    if (!station.hasLocation) {
      return Scaffold(
        appBar: AppBar(title: const Text('موقع المحطة')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.location_off, size: 56, color: Colors.grey),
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

    final point = LatLng(station.latitude, station.longitude);

    return Scaffold(
      appBar: AppBar(
        title: const Text('موقع المحطة'),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          FlutterMap(
            options: MapOptions(initialCenter: point, initialZoom: 15),
            children: [
              TileLayer(
                urlTemplate:
                    'https://basemaps.cartocdn.com/light_all/{z}/{x}/{y}{r}.png',
                retinaMode: RetinaMode.isHighDensity(context),
                userAgentPackageName: 'com.maak.maak',
              ),
              MarkerLayer(markers: [
                Marker(
                  point: point,
                  width: 48,
                  height: 48,
                  alignment: Alignment.topCenter,
                  child: const Icon(Icons.location_on,
                      color: AppColors.navy, size: 44),
                ),
              ]),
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
                  BoxShadow(color: Colors.black12, blurRadius: 10),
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
                        if (station.region.isNotEmpty)
                          Text(station.region,
                              style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: SizedBox(
          height: 50,
          child: ElevatedButton.icon(
            onPressed: () => _openDirections(context, point),
            icon: const Icon(Icons.directions, color: Colors.white),
            label: const Text('الاتجاهات في تطبيق الخرائط',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.navy,
              elevation: 0,
              shape:
                  RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openDirections(BuildContext context, LatLng point) async {
    final geo = Uri.parse(
        'geo:${point.latitude},${point.longitude}?q=${point.latitude},${point.longitude}(${Uri.encodeComponent(station.name)})');
    final web = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=${point.latitude},${point.longitude}');
    if (await canLaunchUrl(geo)) {
      await launchUrl(geo, mode: LaunchMode.externalApplication);
    } else if (await canLaunchUrl(web)) {
      await launchUrl(web, mode: LaunchMode.externalApplication);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر فتح تطبيق الخرائط')),
      );
    }
  }
}
