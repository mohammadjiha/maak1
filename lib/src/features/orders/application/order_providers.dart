import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../addresses/domain/address.dart';
import '../../auth/application/auth_providers.dart';
import '../../stations/application/cart_providers.dart';
import '../../stations/domain/station.dart';
import '../data/order_repository.dart';
import '../domain/order.dart';

final orderRepositoryProvider = Provider<OrderRepository>((ref) {
  if (ref.watch(firebaseReadyProvider)) {
    return FirestoreOrderRepository(FirebaseFirestore.instance);
  }
  return DevOrderRepository();
});

final myOrdersProvider = StreamProvider<List<Order>>((ref) {
  final uid = ref.watch(authStateProvider).value;
  if (uid == null) return Stream.value(const []);
  return ref.watch(orderRepositoryProvider).watchForCustomer(uid);
});

final placeOrderProvider =
    AsyncNotifierProvider<PlaceOrderController, Order?>(
  PlaceOrderController.new,
);

/// يرسل الطلب ثم يفرّغ سلة المحطة. يعيد كائن الطلب عند النجاح.
class PlaceOrderController extends AsyncNotifier<Order?> {
  @override
  Order? build() => null;

  Future<Order?> submit({
    required Station station,
    required Address address,
    String? floorNumber,
    double discount = 0.0,
    String note = '',
    PaymentMethod paymentMethod = PaymentMethod.cash,
  }) async {
    state = const AsyncValue.loading();

    final result = await AsyncValue.guard(() async {
      final uid = ref.read(authRepositoryProvider).currentUserId;
      if (uid == null) throw Exception('انتهت الجلسة، سجّل الدخول من جديد.');

      final lines = ref.read(cartProvider(station.id));
      if (lines.isEmpty) throw Exception('السلة فارغة.');

      final order = Order(
        id: '',
        customerId: uid,
        stationId: station.id,
        stationName: station.name,
        items: [
          for (final line in lines)
            OrderItem(
              productId: line.product.id,
              name: line.product.name,
              price: line.product.price,
              quantity: line.quantity,
            ),
        ],
        deliveryFee: station.deliveryFee,
        status: OrderStatus.pending,
        addressLabel: address.label,
        addressSummary: address.summary,
        addressPhone: address.phone,
        latitude: address.latitude,
        longitude: address.longitude,
        floorNumber: floorNumber,
        discount: discount,
        note: note,
        paymentMethod: paymentMethod,
        stationLat: station.latitude,
        stationLng: station.longitude,
        driverName: 'أحمد محمد',
        driverPhone: '0791234567',
        driverCarType: 'نيسان بيك اب - رقم 12-3456',
        driverRating: 4.9,
        driverLat: station.latitude, // Starts at station
        driverLng: station.longitude,
      );

      final id = await ref.read(orderRepositoryProvider).place(order);
      final finalOrder = order.copyWith(id: id);
      // التفريغ بعد نجاح الإرسال فقط، وإلا ضاعت السلة عند فشل الشبكة.
      ref.read(cartProvider(station.id).notifier).clear();
      return finalOrder;
    });

    state = result;
    return result.value;
  }
}

final updateOrderProvider =
    AsyncNotifierProvider<UpdateOrderController, void>(
  UpdateOrderController.new,
);

class UpdateOrderController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> submit(Order order) async {
    state = const AsyncValue.loading();

    final result = await AsyncValue.guard(() async {
      await ref.read(orderRepositoryProvider).update(order.id, order);
    });

    state = result;
    return !result.hasError;
  }
}
