import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/location/location_service.dart';
import '../../addresses/application/address_providers.dart';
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
/// عنوان التوصيل المختار (دبوسه على الخريطة) ← موقع الجهاز الآن ← الموقع
/// المحفوظ وقت التسجيل ← مركز محافظة المستخدم.
///
/// عنوان التوصيل أولاً: هو المكان الذي تصل إليه المياه، فالمحطات «القريبة»
/// تُحسب منه هو — نفس العنوان الظاهر في الرأس وفي السلة وفي الطلب.
final userLocationProvider = Provider<Coordinates>((ref) {
  final address = ref.watch(selectedAddressProvider);
  if (address != null && address.hasCoordinates) {
    return (lat: address.latitude!, lng: address.longitude!);
  }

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

/// هل المسافات محسوبة من موقع الجهاز الحيّ (لا من عنوان توصيل محفوظ)؟
final usingLiveLocationProvider = Provider<bool>((ref) {
  final address = ref.watch(selectedAddressProvider);
  if (address != null && address.hasCoordinates) return false;
  return ref.watch(deviceLocationProvider).value != null;
});
