import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:maak/src/core/routing/route_path.dart';

void main() {
  // مسار على شكل L: شرقاً ثم شمالاً (كأنه شارعان متعامدان في عمّان).
  final path = RoutePath(const [
    LatLng(31.9500, 35.9100),
    LatLng(31.9500, 35.9150),
    LatLng(31.9550, 35.9150),
  ]);

  test('الطول التراكمي قريب من مجموع المقطعين', () {
    // ~472م شرقاً + ~556م شمالاً.
    expect(path.length, closeTo(1028, 10));
  });

  test('نقطة بجانب الطريق تُثبَّت عليه لا خارجه', () {
    final snap = path.snap(const LatLng(31.9502, 35.9120))!;
    expect(snap.point.latitude, closeTo(31.95, 1e-9));
    expect(snap.offset, closeTo(22, 2));
    expect(snap.along, closeTo(189, 3));
  });

  test('الحركة بين نقطتين تمرّ بالمنعطف لا بخط مستقيم', () {
    final a = path.snap(const LatLng(31.9500, 35.9140))!.along;
    final b = path.snap(const LatLng(31.9510, 35.9150))!.along;
    final mid = path.pointAt((a + b) / 2);
    // منتصف الحركة على أحد الشارعين، لا قطرياً عبر المباني.
    final onEastLeg = (mid.latitude - 31.95).abs() < 1e-9;
    final onNorthLeg = (mid.longitude - 35.915).abs() < 1e-9;
    expect(onEastLeg || onNorthLeg, isTrue);
  });

  test('fromAlong يمنع القفز إلى جزء سابق من المسار', () {
    final snap = path.snap(const LatLng(31.9500, 35.9110), fromAlong: 600)!;
    expect(snap.along, greaterThanOrEqualTo(472 - 5));
  });

  test('المتبقّي يبدأ من موضع المركبة وينتهي عند العميل', () {
    final rest = path.remainingFrom(300);
    expect(rest.first.latitude, closeTo(31.95, 1e-9));
    expect(rest.last, const LatLng(31.9550, 35.9150));
    expect(rest.length, 3);
  });

  test('الاتجاه: شرق ثم شمال', () {
    expect(path.bearingAt(100), closeTo(90, 1));
    expect(path.bearingAt(800), closeTo(0, 1));
  });
}
