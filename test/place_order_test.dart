import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/addresses/domain/address.dart';
import 'package:maak/src/features/auth/application/auth_providers.dart';
import 'package:maak/src/features/auth/data/auth_repository.dart';
import 'package:maak/src/features/onboarding/application/onboarding_providers.dart';
import 'package:maak/src/features/orders/application/order_providers.dart';
import 'package:maak/src/features/orders/domain/order.dart';
import 'package:maak/src/features/stations/application/cart_providers.dart';
import 'package:maak/src/features/stations/application/station_providers.dart';
import 'package:maak/src/features/stations/data/station_repository.dart';
import 'package:maak/src/features/stations/domain/product.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _address = Address(
  id: 'a1',
  label: 'المنزل',
  city: 'العاصمة',
  district: 'قصبة عمان',
  region: 'زهران',
  street: 'شارع الملك فيصل',
  building: '32',
  floor: '3',
  apartment: '8',
  landmark: '',
  phone: '0791234567',
  latitude: 31.95,
  longitude: 35.9,
);

void main() {
  late ProviderContainer container;
  late DevStationRepository stations;
  final station = demoStations
      .firstWhere((s) => s.id == 'naqaa')
      .copyWith(opensAt: '', closesAt: '');

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final auth = DevAuthRepository();
    final session = await auth.sendOtp('+962791234567');
    await auth.verifyOtp(
        verificationId: session.verificationId,
        code: DevAuthRepository.devOtpCode);
    stations = DevStationRepository();
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      authRepositoryProvider.overrideWithValue(auth),
      stationRepositoryProvider.overrideWithValue(stations),
    ]);
  });
  tearDown(() => container.dispose());

  Future<Order?> submit() => container
      .read(placeOrderProvider.notifier)
      .submit(station: station, address: _address);

  test('يرسل طلباً بأسعار المحطة ويفرّغ السلة', () async {
    container.read(cartProvider(station.id).notifier)
      ..setQuantity(demoProducts[0], 4)
      ..setQuantity(demoProducts[1], 1);

    final order = await submit();

    expect(order, isNotNull);
    expect(order!.status, OrderStatus.pending);
    expect(order.subtotal, closeTo(4 * 1.5 + 2.5, 0.001));
    expect(container.read(cartProvider(station.id)), isEmpty);
  });

  test('سعر تغيّر بعد إضافته للسلة: لا يُرسل الطلب ويُحدَّث السعر', () async {
    const stale = Product(
      id: 'gallon5',
      name: 'جالون نبع النقاء 5 لتر',
      description: '',
      price: 1.0, // السعر القديم؛ الحالي 1.5
      category: ProductCategory.gallon,
      isAvailable: true,
    );
    container.read(cartProvider(station.id).notifier).setQuantity(stale, 5);

    expect(await submit(), isNull);
    final line = container.read(cartProvider(station.id)).single;
    expect(line.product.price, 1.5);
    expect(line.quantity, 5);
  });

  test('منتج لم يعد موجوداً يُحذف من السلة ولا يُرسل الطلب', () async {
    const gone = Product(
      id: 'removed',
      name: 'منتج محذوف',
      description: '',
      price: 1,
      category: ProductCategory.gallon,
      isAvailable: true,
    );
    container.read(cartProvider(station.id).notifier).setQuantity(gone, 5);

    expect(await submit(), isNull);
    expect(container.read(cartProvider(station.id)), isEmpty);
  });

  test('محطة مغلقة: لا يُرسل الطلب', () async {
    container
        .read(cartProvider(station.id).notifier)
        .setQuantity(demoProducts[0], 5);
    final order = await container.read(placeOrderProvider.notifier).submit(
        station: station.copyWith(isOpen: false), address: _address);
    expect(order, isNull);
    expect(container.read(cartProvider(station.id)), isNotEmpty);
  });
}
