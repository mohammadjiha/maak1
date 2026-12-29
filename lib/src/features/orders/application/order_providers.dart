import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../addresses/domain/address.dart';
import '../../auth/application/auth_providers.dart';
import '../../profile/application/profile_providers.dart';
import '../../stations/application/cart_providers.dart';
import '../../stations/application/station_providers.dart';
import '../../stations/domain/product.dart';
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

/// ينشئ طلباً تجريبياً حقيقياً في Firebase باسم العميل الحالي على محطة موجودة،
/// ليجرّب العميل التتبّع والمحادثة والتقييم دون الحاجة لطلب فعلي.
final createTestOrderProvider =
    AsyncNotifierProvider<CreateTestOrderController, void>(
  CreateTestOrderController.new,
);

class CreateTestOrderController extends AsyncNotifier<void> {
  Timer? _timer;

  @override
  FutureOr<void> build() {
    ref.onDispose(() => _timer?.cancel());
  }

  Future<bool> create() async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      final uid = ref.read(authRepositoryProvider).currentUserId;
      if (uid == null) throw Exception('انتهت الجلسة، سجّل الدخول من جديد.');

      final stations = ref.read(stationsProvider).value ?? const <Station>[];
      if (stations.isEmpty) {
        throw Exception('لا توجد محطات متاحة لإنشاء طلب تجريبي.');
      }
      final station = stations.firstWhere(
        (s) => s.hasLocation,
        orElse: () => stations.first,
      );

      final profile = ref.read(currentProfileProvider).value;
      // وجهة قريبة من المحطة (~1 كم) لتظهر الحركة بسرعة، لا بعيدة في عمّان.
      final destLat = station.latitude + 0.009;
      final destLng = station.longitude + 0.009;

      final now = DateTime.now();
      final orderNumber = generateOrderNumber(now);

      final order = Order(
        id: '',
        orderNumber: orderNumber,
        customerId: uid,
        customerName: profile?.fullName ?? 'عميل',
        stationId: station.id,
        stationName: station.name,
        items: const [
          OrderItem(
              productId: 'demo1',
              name: 'جالون مياه 18 لتر',
              price: 1.5,
              quantity: 2),
          OrderItem(
              productId: 'demo2',
              name: 'مياه 330 مل (كرتونة)',
              price: 2.5,
              quantity: 1),
        ],
        statusHistory: [
          OrderStatusEvent(
              status: OrderStatus.pending,
              at: now.subtract(const Duration(minutes: 3))),
          OrderStatusEvent(
              status: OrderStatus.preparing,
              at: now.subtract(const Duration(minutes: 2))),
          OrderStatusEvent(
              status: OrderStatus.ready,
              at: now.subtract(const Duration(minutes: 1))),
          OrderStatusEvent(status: OrderStatus.onTheWay, at: now),
        ],
        deliveryFee: station.deliveryFee,
        // نبدأ الطلب "في الطريق" ليتحرّك السائق مباشرة.
        status: OrderStatus.onTheWay,
        addressLabel: 'المنزل (تجريبي)',
        addressSummary: station.region.isEmpty ? 'قرب المحطة' : station.region,
        addressPhone: profile?.phone ?? '',
        latitude: destLat,
        longitude: destLng,
        note: 'طلب تجريبي للتجربة',
        isTest: true,
        paymentMethod: PaymentMethod.cash,
        createdAt: now,
        driverName: 'أحمد محمد',
        driverPhone: '0791234567',
        driverCarType: 'نيسان بيك أب - 12-3456',
        driverRating: 4.9,
        driverLat: station.latitude,
        driverLng: station.longitude,
        stationLat: station.latitude,
        stationLng: station.longitude,
      );

      final orderId = await ref.read(orderRepositoryProvider).place(order);
      _simulateMovement(
        orderId: orderId,
        fromLat: station.latitude,
        fromLng: station.longitude,
        toLat: destLat,
        toLng: destLng,
      );
    });
    state = result;
    return !result.hasError;
  }

  /// يحرّك السائق تدريجياً من المحطة إلى الوجهة (يكتب موقعه في Firebase كل
  /// ثانيتين)، ثم يعلن الوصول — فيراه العميل يتحرّك على الخريطة لحظياً.
  void _simulateMovement({
    required String orderId,
    required double fromLat,
    required double fromLng,
    required double toLat,
    required double toLng,
  }) {
    _timer?.cancel();
    const steps = 30;
    var step = 0;
    final repo = ref.read(orderRepositoryProvider);
    _timer = Timer.periodic(const Duration(seconds: 2), (t) {
      step++;
      final f = step / steps;
      repo.updateDriverLocation(
        orderId,
        fromLat + (toLat - fromLat) * f,
        fromLng + (toLng - fromLng) * f,
      );
      if (step >= steps) {
        t.cancel();
        repo.updateStatus(orderId, OrderStatus.arrived);
      }
    });
  }
}

final placeOrderProvider =
    AsyncNotifierProvider<PlaceOrderController, Order?>(
  PlaceOrderController.new,
);

/// يرسل الطلب ثم يفرّغ سلة المحطة. يعيد كائن الطلب عند النجاح.
class PlaceOrderController extends AsyncNotifier<Order?> {
  @override
  Order? build() => null;

  /// مفتاح المحاولة الحالية: نفس السلة والعنوان والدفع تُرسل بنفس المعرّف
  /// ورقم الطلب، فإعادة المحاولة بعد انقطاع الرد لا تكرّر الطلب.
  String? _attemptKey;
  String? _attemptId;
  String? _attemptNumber;

  Future<Order?> submit({
    required Station station,
    required Address address,
    String? floorNumber,
    double discount = 0.0,
    String note = '',
    PaymentMethod paymentMethod = PaymentMethod.cash,
    double? expectedDeliveryFee,
  }) async {
    state = const AsyncValue.loading();

    final result = await AsyncValue.guard(() async {
      final uid = ref.read(authRepositoryProvider).currentUserId;
      if (uid == null) throw Exception('انتهت الجلسة، سجّل الدخول من جديد.');

      final lines = ref.read(cartProvider(station.id));
      if (lines.isEmpty) throw Exception('السلة فارغة.');
      if (lines.length > kMaxOrderLines) throw Exception(kMaxOrderLinesMessage);
      // قد تبقى السلة مفتوحة طويلاً: نتحقق لحظة الإرسال من الخادم نفسه، لا
      // من نسخة الشاشة ولا من كاش الجهاز.
      station = await _checkStationOnServer(
          station.id, lines, expectedDeliveryFee ?? station.deliveryFee);
      final current = await _checkCartAgainstStore(station.id, lines);
      // رسوم الطابق مرة للطلب من منتجات المحطة الآن (نفس ما تعرضه السلة،
      // فالفحص فوق حدّث السلة إن تغيّرت رسوم الطابق).
      final wantsFloor = floorNumber != null && floorNumber.trim().isNotEmpty;
      final floor = floorQuote(lines.map((l) => current[l.product.id]!));
      if (wantsFloor && floor == null) {
        throw Exception('أصناف طلبك لا تشمل التوصيل للطابق. ألغِ الخيار وأكّد '
            'الطلب من جديد.');
      }

      final profile = ref.read(currentProfileProvider).value;
      final customerName = profile?.fullName ?? '';
      final now = DateTime.now();
      final key = [
        uid,
        station.id,
        for (final l in lines) '${l.product.id}:${l.quantity}:${l.product.price}',
        address.id,
        floorNumber ?? '',
        note,
        paymentMethod.name,
        if (wantsFloor) '${floor!.productId}:${floor.fee}',
      ].join('|');
      if (key != _attemptKey) {
        _attemptKey = key;
        _attemptId = ref.read(orderRepositoryProvider).newOrderId();
        _attemptNumber = generateOrderNumber(now);
      }
      final orderNumber = _attemptNumber!;

      final order = Order(
        id: _attemptId!,
        orderNumber: orderNumber,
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
        statusHistory: [OrderStatusEvent(status: OrderStatus.pending, at: now)],
        createdAt: now,
        addressLabel: address.label,
        addressSummary: address.summary,
        // رقم العنوان البديل إن وُجد، وإلا رقم الحساب — كي تتصل المحطة دائماً.
        addressPhone: address.contactPhone(profile?.phone ?? ''),
        addressLandmark: address.landmark,
        latitude: address.latitude,
        longitude: address.longitude,
        floorNumber: wantsFloor ? floorNumber.trim() : null,
        floorFee: wantsFloor ? floor!.fee : 0.0,
        floorFeeProductId: wantsFloor ? floor!.productId : '',
        discount: discount,
        note: note,
        paymentMethod: paymentMethod,
        stationLat: station.latitude,
        stationLng: station.longitude,
        // مندوب التوصيل هو المحطة نفسها في هذا النموذج (لا سائق وهمي).
        driverName: 'مندوب ${station.name}',
        driverPhone: station.phone,
        driverCarType: 'مركبة توصيل',
        // لا driverRating: تقييم المحطة ليس تقييماً للمندوب.
        driverLat: station.latitude, // يبدأ من المحطة
        driverLng: station.longitude,
      );

      final String id;
      try {
        id = await ref.read(orderRepositoryProvider).place(order);
      } on FirebaseException catch (e) {
        // الخادم رفض الطلب رغم أن السلة طابقت المنتجات والأسعار الحالية:
        // السبب عادة حالة المحطة (مغلقة أو موقوفة أو بلا صاحب حساب مفعّل،
        // كمحطة تجريبية) أو حسابك. «ما عندك صلاحية» هنا تضلّل العميل.
        if (e.code == 'permission-denied') {
          throw Exception('هذه المحطة لا تستقبل طلبات الآن. جرّب محطة '
              'أخرى، وإن تكرّر هذا مع كل المحطات تواصل مع الدعم.');
        }
        rethrow;
      }
      final finalOrder = order.copyWith(id: id);
      _attemptKey = null;
      // التفريغ بعد نجاح الإرسال فقط، وإلا ضاعت السلة عند فشل الشبكة.
      ref.read(cartProvider(station.id).notifier).clear();
      return finalOrder;
    });

    state = result;
    return result.value;
  }

  Future<Station> _checkStationOnServer(
          String stationId, List<CartLine> lines, double expectedFee) =>
      _checkStationOnServerImpl(ref, stationId, lines, expectedFee);

  /// يطابق السلة مع منتجات المحطة الحالية قبل الإرسال: سعر الطلب يُثبَّت من
  /// السلة، فلو غيّر صاحب المحطة السعر أو أخفى منتجاً أو نفد بعد إضافته
  /// للسلة لوصل الطلب بسعر قديم أو بصنف غير موجود.
  Future<Map<String, Product>> _checkCartAgainstStore(
      String stationId, List<CartLine> lines) async {
    final List<Product> fresh;
    try {
      fresh = await ref.read(stationRepositoryProvider).fetchProducts(stationId);
    } catch (_) {
      throw Exception(_offlineMessage);
    }
    final current = {for (final p in fresh) p.id: p};
    final cart = ref.read(cartProvider(stationId).notifier);
    for (final line in lines) {
      final now = current[line.product.id];
      if (now == null || !now.published || !now.isAvailable) {
        cart.setQuantity(line.product, 0);
        throw Exception('«${line.product.name}» لم يعد متوفراً فحذفناه من '
            'السلة. راجع السلة وأكّد الطلب من جديد.');
      }
      if (now.price != line.product.price) {
        cart.setQuantity(now, line.quantity);
        throw Exception('تغيّر سعر «${now.name}» إلى '
            '${now.price.toStringAsFixed(2)} د.أ وحدّثناه في السلة. راجع '
            'المجموع وأكّد الطلب من جديد.');
      }
      if (now.floorDeliveryAvailable != line.product.floorDeliveryAvailable ||
          now.floorDeliveryFee != line.product.floorDeliveryFee) {
        cart.setQuantity(now, line.quantity);
        throw Exception('غيّرت المحطة رسوم التوصيل للطابق وحدّثناها في '
            'السلة. راجع المجموع وأكّد الطلب من جديد.');
      }
    }
    return current;
  }
}

const _offlineMessage = 'لا يوجد اتصال بالإنترنت. نحتاج الاتصال لنتأكد من '
    'أسعار المحطة الحالية قبل إرسال الطلب.';

/// يقرأ المحطة من الخادم لحظة الإرسال ويتأكد أن ما وافق عليه العميل ما زال
/// صحيحاً: المحطة ظاهرة ومفتوحة، والحد الأدنى مستوفى، ورسوم التوصيل هي التي
/// رآها. يعيد نسخة الخادم لتُبنى منها لقطة الطلب.
Future<Station> _checkStationOnServerImpl(
  Ref ref,
  String stationId,
  List<CartLine> lines,
  double expectedDeliveryFee,
) async {
  final Station? fresh;
  try {
    fresh = await ref.read(stationRepositoryProvider).fetchStation(stationId);
  } catch (_) {
    throw Exception(_offlineMessage);
  }
  final live = ref.read(firebaseReadyProvider);
  if (fresh == null || !isCustomerVisible(fresh, live: live)) {
    throw Exception('هذه المحطة لم تعد تستقبل طلبات.');
  }
  if (!fresh.isOpenNow) {
    throw Exception('المحطة مغلقة الآن، لا يمكن الطلب حتى تفتح.');
  }
  final count = lines.fold<int>(0, (n, l) => n + l.quantity);
  if (fresh.minOrderGallons > 0 && count < fresh.minOrderGallons) {
    throw Exception('صار الحد الأدنى للطلب ${fresh.minOrderGallons} قطع. '
        'أضف ${fresh.minOrderGallons - count} بعد ثم أكّد الطلب.');
  }
  if (fresh.deliveryFee != expectedDeliveryFee) {
    throw Exception('غيّرت المحطة رسوم التوصيل إلى '
        '${fresh.deliveryFee.toStringAsFixed(2)} د.أ. راجع المجموع وأكّد '
        'الطلب من جديد.');
  }
  return fresh;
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

  Future<bool> _run(Future<void> Function() action) async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(action);
    state = result;
    return !result.hasError;
  }

  /// صاحب المحطة يلغي الطلب (في أي مرحلة قبل التسليم) مع سبب يراه العميل.
  Future<bool> reject(String orderId, {String? reason}) => _run(() => ref
      .read(orderRepositoryProvider)
      .cancel(orderId, by: 'station', reason: reason));

  /// العميل يلغي طلبه (مسموح قبل قبول المحطة فقط — تفرضه القواعد).
  Future<bool> cancelByCustomer(String orderId) => _run(() => ref
      .read(orderRepositoryProvider)
      .cancel(orderId, by: 'customer', reason: 'ألغاه العميل'));

  /// العميل يؤكّد استلام الطلب فيصبح تم التوصيل.
  Future<bool> confirmDelivery(String orderId) => _run(() =>
      ref.read(orderRepositoryProvider).markDelivered(orderId, by: 'customer'));

  /// صاحب المحطة يؤكّد التسليم بنفسه حين لا يؤكّده العميل (طلب عالق على «وصل»).
  Future<bool> markDeliveredByStation(String orderId) => _run(() =>
      ref.read(orderRepositoryProvider).markDelivered(orderId, by: 'station'));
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
