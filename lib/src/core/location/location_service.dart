import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

/// نتيجة محاولة تحديد الموقع.
sealed class LocationResult {
  const LocationResult();
}

class LocationGranted extends LocationResult {
  const LocationGranted(this.latitude, this.longitude);
  final double latitude;
  final double longitude;
}

class LocationDenied extends LocationResult {
  const LocationDenied(this.message);
  final String message;
}

final locationServiceProvider = Provider((ref) => const LocationService());

class LocationService {
  const LocationService();

  Future<LocationResult> requestCurrentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return const LocationDenied('خدمة الموقع مغلقة، فعّلها من إعدادات الجهاز.');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.deniedForever) {
      return const LocationDenied(
        'رُفض إذن الموقع نهائياً، فعّله من إعدادات التطبيق.',
      );
    }
    if (permission == LocationPermission.denied) {
      return const LocationDenied('لم يُمنح إذن الوصول للموقع.');
    }

    final position = await Geolocator.getCurrentPosition();
    return LocationGranted(position.latitude, position.longitude);
  }
}
