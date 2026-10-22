import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

/// نتيجة إسقاط نقطة GPS على مسار الطرق.
@immutable
class RouteSnap {
  const RouteSnap({
    required this.point,
    required this.along,
    required this.offset,
  });

  /// أقرب نقطة على الطريق.
  final LatLng point;

  /// المسافة بالأمتار من بداية المسار حتى [point].
  final double along;

  /// بُعد الموقع الأصلي عن الطريق بالأمتار (كبيرة = خرج عن المسار).
  final double offset;
}

/// مسار طرق (من OSRM) مع أطوال تراكمية، لتثبيت المركبة على الطريق
/// وتحريكها على منحنياته بدل الخطوط المستقيمة.
class RoutePath {
  RoutePath(List<LatLng> points)
    : points = List.unmodifiable(points),
      _cum = _cumulative(points);

  final List<LatLng> points;

  /// _cum[i] = طول المسار من البداية حتى points[i] بالأمتار.
  final List<double> _cum;

  bool get isValid => points.length >= 2;

  /// الطول الكلي بالأمتار.
  double get length => _cum.isEmpty ? 0 : _cum.last;

  /// يُسقط [p] على أقرب مقطع من المسار. [fromAlong] يتجاهل المقاطع التي
  /// تنتهي قبله، فلا تقفز المركبة إلى جزء سابق يمرّ بجوار الجزء الحالي.
  RouteSnap? snap(LatLng p, {double fromAlong = 0}) {
    if (!isValid) return null;
    final cosLat = math.cos(p.latitude * _deg);
    RouteSnap? best;
    for (var i = 0; i < points.length - 1; i++) {
      if (_cum[i + 1] < fromAlong) continue;
      // إحداثيات محلية بالأمتار حول p (دقيقة لمسافات المدينة).
      final ax = (points[i].longitude - p.longitude) * cosLat * _mPerDeg;
      final ay = (points[i].latitude - p.latitude) * _mPerDeg;
      final bx = (points[i + 1].longitude - p.longitude) * cosLat * _mPerDeg;
      final by = (points[i + 1].latitude - p.latitude) * _mPerDeg;
      final dx = bx - ax;
      final dy = by - ay;
      final len2 = dx * dx + dy * dy;
      final t = len2 == 0 ? 0.0 : (-(ax * dx + ay * dy) / len2).clamp(0.0, 1.0);
      final cx = ax + dx * t;
      final cy = ay + dy * t;
      final offset = math.sqrt(cx * cx + cy * cy);
      if (best == null || offset < best.offset) {
        best = RouteSnap(
          point: _lerp(points[i], points[i + 1], t),
          along: _cum[i] + (_cum[i + 1] - _cum[i]) * t,
          offset: offset,
        );
      }
    }
    return best;
  }

  /// النقطة على المسار بعد [along] متراً من بدايته.
  LatLng pointAt(double along) {
    if (points.isEmpty) return const LatLng(0, 0);
    if (along <= 0) return points.first;
    if (along >= length) return points.last;
    final i = _segmentAt(along);
    final segLen = _cum[i + 1] - _cum[i];
    final t = segLen == 0 ? 0.0 : (along - _cum[i]) / segLen;
    return _lerp(points[i], points[i + 1], t);
  }

  /// اتجاه الحركة (0 = شمال، 90 = شرق) عند [along].
  double bearingAt(double along) {
    if (!isValid) return 0;
    final i = _segmentAt(along.clamp(0, length));
    final a = points[i];
    final b = points[i + 1];
    final y = (b.longitude - a.longitude) * math.cos(a.latitude * _deg);
    final x = b.latitude - a.latitude;
    return (math.atan2(y, x) / _deg + 360) % 360;
  }

  /// الجزء المتبقّي من المسار ابتداءً من [along] (لرسم ما بقي فقط).
  List<LatLng> remainingFrom(double along) {
    if (!isValid) return points;
    if (along <= 0) return points;
    if (along >= length) return [points.last];
    final i = _segmentAt(along);
    return [pointAt(along), ...points.skip(i + 1)];
  }

  /// فهرس المقطع الذي يحوي [along] (بحث ثنائي).
  int _segmentAt(double along) {
    var lo = 0;
    var hi = points.length - 2;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (_cum[mid] <= along) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  static const _deg = math.pi / 180;
  static const _mPerDeg = 6371000 * _deg;

  static LatLng _lerp(LatLng a, LatLng b, double t) => LatLng(
    a.latitude + (b.latitude - a.latitude) * t,
    a.longitude + (b.longitude - a.longitude) * t,
  );

  static List<double> _cumulative(List<LatLng> pts) {
    final out = <double>[];
    var sum = 0.0;
    for (var i = 0; i < pts.length; i++) {
      if (i > 0) sum += _meters(pts[i - 1], pts[i]);
      out.add(sum);
    }
    return out;
  }

  /// مسافة تقريبية بالأمتار بنفس إسقاط [snap] ليبقى القياس متّسقاً.
  static double _meters(LatLng a, LatLng b) {
    final cosLat = math.cos((a.latitude + b.latitude) / 2 * _deg);
    final dx = (b.longitude - a.longitude) * cosLat * _mPerDeg;
    final dy = (b.latitude - a.latitude) * _mPerDeg;
    return math.sqrt(dx * dx + dy * dy);
  }
}
