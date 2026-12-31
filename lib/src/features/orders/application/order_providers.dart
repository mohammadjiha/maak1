import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/persistence/local_store.dart';
import '../../addresses/domain/address.dart';
import '../../auth/application/auth_providers.dart';
import '../../onboarding/application/onboarding_providers.dart';
import '../../profile/application/profile_providers.dart';
import '../../stations/application/cart_providers.dart';
import '../../stations/application/station_providers.dart';
import '../../stations/domain/order_limits.dart';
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
  ///
  /// المحاولة تُحفظ لكل محطة على الجهاز (لا في الذاكرة فقط): لو أُغلق التطبيق
  /// بعد أن وصل الطلب للخادم وقبل أن يصل الرد، نعرف عند الفتح التالي أن
  /// الطلب موجود فلا نكرّره ولا نُبقي أصنافه في السلة.
  final Map<String, CheckoutAttempt> _memoryAttempts = {};

  CheckoutAttempts get _attempts => CheckoutAttempts(ref, _memoryAttempts);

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

      // لقطة السلة لحظة الضغط: هذا نطاق الطلب. ما يُضاف بعدها يبقى في السلة.
      final lines = ref.read(cartProvider(station.id));
      if (lines.isEmpty) throw Exception('السلة فارغة.');
      if (lines.length > kMaxOrderLines) throw Exception(kMaxOrderLinesMessage);
      // قد تبقى السلة مفتوحة طويلاً: نتحقق لحظة الإرسال من الخادم نفسه، لا
      // من نسخة الشاشة ولا من كاش الجهاز.
      final expectedFee = expectedDeliveryFee ??
          orderDeliveryFee(station, lines.map((l) => l.product));
      station = await _checkStationOnServer(station.id);
      final current = await _checkCartAgainstStore(station.id, lines);
      final deliveryFee = orderDeliveryFee(
          station, lines.map((l) => current[l.product.id]!));
      if (deliveryFee != expectedFee) {
        throw Exception('غيّرت المحطة رسوم التوصيل إلى '
            '${deliveryFee.toStringAsFixed(2)} د.أ. راجع المجموع وأكّد '
            'الطلب من جديد.');
      }
      // حدود الطلب بقيم الخادم الآن (لكل منتج وللمحطة). لا نغيّر كمية العميل
      // تلقائياً: يرى القاعدة ويصحّح بنفسه.
      final violations = orderLimitViolations(station, [
        for (final l in lines)
          (product: current[l.product.id]!, quantity: l.quantity),
      ]);
      if (violations.isNotEmpty) {
        throw Exception('${violations.first.message} عدّل السلة ثم أكّد '
            'الطلب.');
      }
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
      final repo = ref.read(orderRepositoryProvider);
      var attempt = _attempts.load(uid, station.id);
      if (attempt != null && attempt.key != key) {
        // محاولة سابقة بمحتوى مختلف: هل وصلت للخادم رغم أن ردّها لم يصل؟
        final bool reached;
        try {
          reached = await repo.existsOnServer(attempt.id);
        } catch (_) {
          throw Exception(_offlineMessage);
        }
        if (reached) {
          ref
              .read(cartProvider(station.id).notifier)
              .removePurchased(attempt.items);
          _attempts.clear(uid, station.id);
          await ref
              .read(localStoreProvider)
              .remove(uid, StoreNamespace.checkoutDraft, station.id);
          throw Exception('طلبك السابق من ${station.name} وصل للمحطة فعلاً '
              '(رقم ${attempt.number}) فأزلنا أصنافه من السلة. تابعه من '
              '«طلباتي»، وراجع ما بقي في السلة قبل طلب جديد.');
        }
        attempt = null;
      }
      attempt ??= CheckoutAttempt(
        key: key,
        id: repo.newOrderId(),
        number: generateOrderNumber(now),
        items: {for (final l in lines) l.product.id: l.quantity},
      );
      _attempts.save(uid, station.id, attempt);
      final orderNumber = attempt.number;

      final order = Order(
        id: attempt.id,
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
        deliveryFee: deliveryFee,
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
        // نسخة من موقع المحطة المسجّل (القواعد تطابقها مع وثيقة المحطة).
        stationLat: station.hasLocation ? station.latitude : null,
        stationLng: station.hasLocation ? station.longitude : null,
        // مندوب التوصيل هو المحطة نفسها في هذا النموذج (لا سائق وهمي).
        driverName: 'مندوب ${station.name}',
        driverPhone: station.phone,
        driverCarType: 'مركبة توصيل',
        // لا driverRating: تقييم المحطة ليس تقييماً للمندوب. ولا موقع مندوب
        // عند الإنشاء: موقعه الحقيقي يُكتب فقط حين يبدأ التوصيل فعلاً، فلا
        // تظهر «مركبة» عند المحطة لم يبثّ أحد موقعها.
      );

      final String id;
      try {
        id = await repo.place(order);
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
      _attempts.clear(uid, station.id);
      // بعد نجاح الإرسال فقط، وإلا ضاعت السلة عند فشل الشبكة. نطرح الكميات
      // التي أُرسلت فعلاً: ما أضافه العميل أثناء الإرسال يبقى، وسلال المحطات
      // الأخرى لا تُمسّ.
      ref
          .read(cartProvider(station.id).notifier)
          .removePurchased(attempt.items);
      // اكتمل الطلب: مسودة إتمامه لم تعد غير مكتملة.
      await ref
          .read(localStoreProvider)
          .remove(uid, StoreNamespace.checkoutDraft, station.id);
      return finalOrder;
    });

    state = result;
    return result.value;
  }

  Future<Station> _checkStationOnServer(String stationId) =>
      _checkStationOnServerImpl(ref, stationId);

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
      // يُحدَّث بلا إيقاف: submit يقارن رسوم الطلب كله بما رآه العميل.
      if (now.freeShipping != line.product.freeShipping) {
        cart.setQuantity(now, line.quantity);
      }
    }
    return current;
  }
}

const _offlineMessage = 'لا يوجد اتصال بالإنترنت. نحتاج الاتصال لنتأكد من '
    'أسعار المحطة الحالية قبل إرسال الطلب.';

/// يقرأ المحطة من الخادم لحظة الإرسال ويتأكد أن ما وافق عليه العميل ما زال
/// صحيحاً: المحطة ظاهرة ومفتوحة (الحدود ورسوم التوصيل تُفحص في submit بعد
/// قراءة المنتجات). يعيد نسخة الخادم لتُبنى منها لقطة الطلب.
Future<Station> _checkStationOnServerImpl(
  Ref ref,
  String stationId,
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
  // حدود الطلب للمحطة (الوحدات وقيمة المنتجات) تُفحص بعد مطابقة المنتجات
  // الحالية في submit، مع حدود كل منتج.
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
  /// [cashReceived]: استلمت المحطة المبلغ نقداً.
  Future<bool> markDeliveredByStation(String orderId,
          {bool cashReceived = false}) =>
      _run(() => ref.read(orderRepositoryProvider).markDelivered(orderId,
          by: 'station', cashReceived: cashReceived));

  /// تأكيد استلام النقد بعد التسليم. [by]: station أو driver.
  Future<bool> confirmCash(String orderId, {required String by}) => _run(
      () => ref.read(orderRepositoryProvider).confirmCash(orderId, by: by));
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

/// محاولة إرسال طلب لمحطة واحدة: معرّف الطلب ورقمه ثابتان لنفس المحتوى،
/// والكميات التي أُرسلت (لتُطرح من السلة بعد النجاح).
class CheckoutAttempt {
  const CheckoutAttempt({
    required this.key,
    required this.id,
    required this.number,
    required this.items,
  });

  final String key;
  final String id;
  final String number;

  /// معرّف المنتج ← الكمية المرسلة.
  final Map<String, int> items;

  Map<String, dynamic> toJson() =>
      {'key': key, 'id': id, 'number': number, 'items': items};

  static CheckoutAttempt? fromJson(Object? json) {
    if (json is! Map) return null;
    final items = json['items'];
    if (json['key'] is! String || json['id'] is! String || items is! Map) {
      return null;
    }
    return CheckoutAttempt(
      key: json['key'] as String,
      id: json['id'] as String,
      number: json['number'] as String? ?? '',
      items: {
        for (final e in items.entries)
          if (e.key is String && e.value is int) e.key as String: e.value as int,
      },
    );
  }
}

/// تخزين محاولات الإرسال لكل حساب ومحطة على الجهاز (وفي الذاكرة إن لم يتوفر).
class CheckoutAttempts {
  CheckoutAttempts(Ref ref, this._memory)
      : _prefsOf = (() => ref.read(sharedPreferencesProvider));

  /// نفس التخزين من خارج المزوّدات (استعادة الإقلاع).
  CheckoutAttempts.withPrefs(SharedPreferences? prefs)
      : _prefsOf = (() => prefs),
        _memory = {};

  final SharedPreferences? Function() _prefsOf;
  final Map<String, CheckoutAttempt> _memory;

  static String storageKey(String uid, String stationId) =>
      'checkout_attempt_v1_${uid}_$stationId';

  SharedPreferences? get _prefs {
    try {
      return _prefsOf();
    } catch (_) {
      return null;
    }
  }

  CheckoutAttempt? load(String uid, String stationId) {
    final key = storageKey(uid, stationId);
    final prefs = _prefs;
    if (prefs == null) return _memory[key];
    final raw = prefs.getString(key);
    if (raw == null) return null;
    try {
      return CheckoutAttempt.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  void save(String uid, String stationId, CheckoutAttempt attempt) {
    final key = storageKey(uid, stationId);
    _memory[key] = attempt;
    _prefs?.setString(key, jsonEncode(attempt.toJson()));
  }

  void clear(String uid, String stationId) {
    final key = storageKey(uid, stationId);
    _memory.remove(key);
    _prefs?.remove(key);
  }
}
