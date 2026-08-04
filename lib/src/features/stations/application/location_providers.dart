import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/location/location_service.dart';
import '../../profile/application/profile_providers.dart';
import '../../profile/domain/jordan_places.dart';

typedef Coordinates = ({double lat, double lng});

/// آخر ملاذ حين لا يتوفر موقع ولا مدينة معروفة.
const _lastResortCenter = (lat: 31.9539, lng: 35.9106);

/// موقع الجهاز الحالي، أو null إن رُفض الإذن أو تعذّر تحديده.
final deviceLocationProvider =
    AsyncNotifierProvider<DeviceLocationNotifier, Coordinates?>(
  DeviceLocationNotifier.new,
);

class DeviceLocationNotifier extends AsyncNotifier<Coordinates?> {
  @override
  Future<Coordinates?> build() => _read();

  Future<Coordinates?> _read() async {
    final result =
        await ref.read(locationServiceProvider).requestCurrentPosition();
    return switch (result) {
      LocationGranted(:final latitude, :final longitude) => (
          lat: latitude,
          lng: longitude,
        ),
      LocationDenied() => null,
    };
  }

  /// يعيد قراءة الموقع — يُستدعى من زر "موقعي".
  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(_read);
  }
}

/// نقطة الإسناد لحساب المسافات وتوسيط الخريطة، بالترتيب:
/// موقع الجهاز الآن ← الموقع المحفوظ وقت التسجيل ← مركز مدينة المستخدم.
/// لا نفترض عمّان لمن سجّل من مدينة أخرى.
final userLocationProvider = Provider<Coordinates>((ref) {
  final device = ref.watch(deviceLocationProvider).value;
  if (device != null) return device;

  final profile = ref.watch(currentProfileProvider).value;

  final lat = profile?.latitude;
  final lng = profile?.longitude;
  if (lat != null && lng != null) return (lat: lat, lng: lng);

  final cityCenter = jordanCityCenters[profile?.city];
  if (cityCenter != null) return cityCenter;

  return _lastResortCenter;
});

/// هل نعرض للمستخدم أن الموقع الحيّ غير متاح؟
final usingLiveLocationProvider = Provider<bool>((ref) {
  return ref.watch(deviceLocationProvider).value != null;
});
