import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../map/map_config.dart';

/// نتيجة توجيه: نقاط المسار على الطرق + المسافة والزمن الحقيقيان.
@immutable
class RouteResult {
  const RouteResult({
    required this.points,
    required this.distanceKm,
    required this.durationMin,
  });

  final List<LatLng> points;
  final double distanceKm;
  final double durationMin;
}

/// يجلب مسار القيادة الحقيقي بين نقطتين من خادم متوافق مع OSRM
/// (العنوان من [MapConfig.routingBaseUrl]).
class RouteService {
  Future<RouteResult?> route(LatLng from, LatLng to) async {
    final url = Uri.parse(
      '${MapConfig.routingBaseUrl}/route/v1/driving/'
      '${from.longitude},${from.latitude};${to.longitude},${to.latitude}'
      '?overview=full&geometries=geojson',
    );

    try {
      final response = await http.get(
        url,
        headers: const {'User-Agent': MapConfig.userAgent},
      ).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final routes = json['routes'] as List<dynamic>?;
      if (routes == null || routes.isEmpty) return null;

      final route = routes.first as Map<String, dynamic>;
      final geometry = route['geometry'] as Map<String, dynamic>;
      final coords = geometry['coordinates'] as List<dynamic>;

      // OSRM يعيد [lng, lat].
      final points = [
        for (final c in coords)
          LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()),
      ];

      return RouteResult(
        points: points,
        distanceKm: (route['distance'] as num).toDouble() / 1000,
        durationMin: (route['duration'] as num).toDouble() / 60,
      );
    } catch (error) {
      debugPrint('تعذّر جلب المسار: $error');
      return null;
    }
  }
}

final routeServiceProvider = Provider<RouteService>((ref) => RouteService());
