import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../addresses/domain/address.dart';
import '../../auth/application/auth_providers.dart';
import '../../profile/application/profile_providers.dart';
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

/// طلب واحد متابَع لحظياً — للتتبّع الحيّ عند العميل والسائق.
final orderStreamProvider =
    StreamProvider.family<Order?, String>((ref, orderId) {
  return ref.watch(orderRepositoryProvider).watchOne(orderId);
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

      final customerName = ref.read(currentProfileProvider).value?.fullName ?? '';

      final order = Order(
        id: '',
        customerId: uid,
        customerName: customerName,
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

/// إجراءات تغيير حالة الطلب — يستخدمها صاحب المحطة والعميل.
///
/// انتقالات صاحب المحطة: قبول ← تجهيز، تحديد جاهز، إخراج للتوصيل (في الطريق)،
/// تأكيد وصول المركبة. وانتقال العميل: تأكيد الاستلام (تم التوصيل).
final orderActionsProvider =
    AsyncNotifierProvider<OrderActionsController, void>(
  OrderActionsController.new,
);

class OrderActionsController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> _setStatus(String orderId, OrderStatus status) async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      await ref.read(orderRepositoryProvider).updateStatus(orderId, status);
    });
    state = result;
    return !result.hasError;
  }

  /// صاحب المحطة يقبل الطلب فيصبح قيد التجهيز مباشرة.
  Future<bool> acceptAndPrepare(String orderId) =>
      _setStatus(orderId, OrderStatus.preparing);

  /// صاحب المحطة يحدّد الطلب جاهزاً.
  Future<bool> markReady(String orderId) =>
      _setStatus(orderId, OrderStatus.ready);

  /// صاحب المحطة يُخرج الطلب للتوصيل.
  Future<bool> dispatch(String orderId) =>
      _setStatus(orderId, OrderStatus.onTheWay);

  /// وصول المركبة إلى موقع العميل (يُنبَّه العميل لتأكيد الاستلام).
  Future<bool> markArrived(String orderId) =>
      _setStatus(orderId, OrderStatus.arrived);

  /// صاحب المحطة يلغي الطلب.
  Future<bool> reject(String orderId) =>
      _setStatus(orderId, OrderStatus.cancelled);

  /// العميل يؤكّد استلام الطلب فيصبح تم التوصيل.
  Future<bool> confirmDelivery(String orderId) =>
      _setStatus(orderId, OrderStatus.delivered);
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
