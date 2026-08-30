import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart' hide Order;

import '../domain/order.dart';

abstract class OrderRepository {
  Future<String> place(Order order);

  /// طلبات عميل واحد، الأحدث أولاً.
  Stream<List<Order>> watchForCustomer(String customerId);

  /// طلبات محطة واحدة، الأحدث أولاً — تُستخدم في لوحة صاحب المحطة وتحليلاتها.
  Stream<List<Order>> watchForStation(String stationId);

  /// يتابع طلباً واحداً لحظياً — للتتبّع الحيّ (موقع السائق والحالة).
  Stream<Order?> watchOne(String orderId);

  /// يحدّث موقع السائق أثناء التوصيل — يبثّه صاحب المحطة/السائق.
  Future<void> updateDriverLocation(String orderId, double lat, double lng);

  /// يحجز توصيل الطلب لهذا الجهاز فيمنع بثّ جهاز آخر. يعيد true إن نجح الحجز
  /// (لا جهاز آخر يحجزه)، وfalse إن كان محجوزاً من جهاز مختلف.
  Future<bool> claimDelivery(String orderId, String deviceId);

  /// يحرّر حجز التوصيل إن كان هذا الجهاز هو الحاجز.
  Future<void> releaseDelivery(String orderId, String deviceId);

  Future<void> cancel(String orderId);

  Future<void> update(String orderId, Order order);

  /// يحدّث حالة الطلب فقط — يستخدمه صاحب المحطة (قبول/جاهز/في الطريق/وصل)
  /// والعميل (تأكيد التوصيل).
  Future<void> updateStatus(String orderId, OrderStatus status);
}

class FirestoreOrderRepository implements OrderRepository {
  FirestoreOrderRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _orders =>
      _firestore.collection('orders');

  @override
  Future<String> place(Order order) async {
    final doc = await _orders.add(order.toMap());
    return doc.id;
  }

  // نرتّب في التطبيق بدل orderBy في الاستعلام، فلا نحتاج فهرساً مركّباً
  // (فلتر + ترتيب) في Firestore.
  List<Order> _sortedByNewest(QuerySnapshot<Map<String, dynamic>> snapshot) {
    final list = snapshot.docs
        .map((doc) => Order.fromMap(doc.id, doc.data()))
        .toList();
    list.sort((a, b) => (b.createdAt ?? DateTime(0))
        .compareTo(a.createdAt ?? DateTime(0)));
    return list;
  }

  @override
  Stream<List<Order>> watchForCustomer(String customerId) {
    return _orders
        .where('customerId', isEqualTo: customerId)
        .snapshots()
        .map(_sortedByNewest);
  }

  @override
  Stream<List<Order>> watchForStation(String stationId) {
    return _orders
        .where('stationId', isEqualTo: stationId)
        .snapshots()
        .map(_sortedByNewest);
  }

  @override
  Stream<Order?> watchOne(String orderId) {
    return _orders.doc(orderId).snapshots().map(
          (doc) => doc.exists ? Order.fromMap(doc.id, doc.data()!) : null,
        );
  }

  @override
  Future<void> updateDriverLocation(String orderId, double lat, double lng) {
    return _orders.doc(orderId).update({
      'driverLocation': {'lat': lat, 'lng': lng},
    });
  }

  @override
  Future<bool> claimDelivery(String orderId, String deviceId) {
    final ref = _orders.doc(orderId);
    return _firestore.runTransaction<bool>((tx) async {
      final snap = await tx.get(ref);
      final current = (snap.data()?['driverDeviceId'] as String?) ?? '';
      if (current.isNotEmpty && current != deviceId) return false;
      tx.set(ref, {'driverDeviceId': deviceId}, SetOptions(merge: true));
      return true;
    });
  }

  @override
  Future<void> releaseDelivery(String orderId, String deviceId) {
    final ref = _orders.doc(orderId);
    return _firestore.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final current = (snap.data()?['driverDeviceId'] as String?) ?? '';
      if (current == deviceId) {
        tx.set(ref, {'driverDeviceId': ''}, SetOptions(merge: true));
      }
    });
  }

  @override
  Future<void> cancel(String orderId) {
    return _orders.doc(orderId).update({'status': OrderStatus.cancelled.name});
  }

  @override
  Future<void> update(String orderId, Order order) {
    return _orders.doc(orderId).update(order.toMap());
  }

  @override
  Future<void> updateStatus(String orderId, OrderStatus status) {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    return _orders.doc(orderId).update({
      'status': status.name,
      'statusUpdatedAt': nowIso,
      // نُلحق الحدث بسجل الحالات ليبقى تاريخ الطلب كاملاً.
      'statusHistory': FieldValue.arrayUnion([
        {'status': status.name, 'at': nowIso},
      ]),
    });
  }
}

/// نسخة في الذاكرة لتشغيل الواجهة بدون Firebase.
class DevOrderRepository implements OrderRepository {
  DevOrderRepository() {
    // نبذر طلبات تجريبية لمحطة العرض حتى تمتلئ لوحة التحليلات ببيانات واقعية.
    _orders.addAll(_demoStationOrders());
  }

  final _orders = <Order>[];
  final _controller = StreamController<List<Order>>.broadcast();
  var _nextId = 1;

  void _emit() => _controller.add(List.unmodifiable(_orders));

  @override
  Future<String> place(Order order) async {
    final id = 'o${_nextId++}';
    _orders.insert(0, Order.fromMap(id, order.toMap()));
    _emit();
    return id;
  }

  @override
  Stream<List<Order>> watchForCustomer(String customerId) async* {
    yield _orders.where((o) => o.customerId == customerId).toList();
    yield* _controller.stream.map(
      (orders) => orders.where((o) => o.customerId == customerId).toList(),
    );
  }

  @override
  Stream<List<Order>> watchForStation(String stationId) async* {
    List<Order> forStation(List<Order> all) => all
        .where((o) => o.stationId == stationId)
        .toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(0))
          .compareTo(a.createdAt ?? DateTime(0)));

    yield forStation(_orders);
    yield* _controller.stream.map(forStation);
  }

  Order? _findOrNull(String orderId) {
    for (final o in _orders) {
      if (o.id == orderId) return o;
    }
    return null;
  }

  @override
  Stream<Order?> watchOne(String orderId) async* {
    yield _findOrNull(orderId);
    yield* _controller.stream.map((_) => _findOrNull(orderId));
  }

  @override
  Future<void> updateDriverLocation(
      String orderId, double lat, double lng) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;
    _orders[index] =
        _orders[index].copyWith(driverLat: lat, driverLng: lng);
    _emit();
  }

  // في وضع التطوير (جهاز واحد) الحجز ينجح دائماً.
  @override
  Future<bool> claimDelivery(String orderId, String deviceId) async => true;

  @override
  Future<void> releaseDelivery(String orderId, String deviceId) async {}

  @override
  Future<void> cancel(String orderId) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;
    final old = _orders[index];
    _orders[index] = Order.fromMap(orderId, {
      ...old.toMap(),
      'status': OrderStatus.cancelled.name,
    });
    _emit();
  }

  @override
  Future<void> update(String orderId, Order order) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;
    _orders[index] = Order.fromMap(orderId, order.toMap());
    _emit();
  }

  @override
  Future<void> updateStatus(String orderId, OrderStatus status) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;
    final current = _orders[index];
    _orders[index] = current.copyWith(
      status: status,
      statusHistory: [
        ...current.statusHistory,
        OrderStatusEvent(status: status, at: DateTime.now()),
      ],
    );
    _emit();
  }

  /// طلبات تجريبية لمحطة "naqaa" موزّعة على مدار السنة، بحالات ومنتجات
  /// وأوقات متنوّعة، لتُنتج تحليلات واقعية في لوحة صاحب المحطة.
  static List<Order> _demoStationOrders() {
    final rand = math.Random(7);
    final now = DateTime.now();

    // (المعرّف، الاسم، السعر بالدينار).
    const products = <(String, String, double)>[
      ('p330', 'مياه 330 مل', 2.5),
      ('p600', 'مياه 600 مل', 3.0),
      ('p200', 'مياه 200 مل', 2.0),
    ];

    // ساعات مرجّحة نحو الظهر والمساء لتظهر ذروة واقعية.
    const hourPool = <int>[
      8, 9, 10, 11, 12, 12, 13, 13, 14, 14, 17, 18, 18, 19, 19, 20, 20, 21, 22,
    ];

    // نحو 70% مكتملة، 20% قيد التنفيذ، 10% ملغاة.
    const statusPool = <OrderStatus>[
      OrderStatus.delivered,
      OrderStatus.delivered,
      OrderStatus.delivered,
      OrderStatus.delivered,
      OrderStatus.delivered,
      OrderStatus.delivered,
      OrderStatus.delivered,
      OrderStatus.pending,
      OrderStatus.preparing,
      OrderStatus.cancelled,
    ];

    Order make(int i, int minDays, int maxDays) {
      final daysAgo = minDays + rand.nextInt(maxDays - minDays + 1);
      final hour = hourPool[rand.nextInt(hourPool.length)];
      final minute = rand.nextInt(60);
      var created = DateTime(now.year, now.month, now.day, hour, minute)
          .subtract(Duration(days: daysAgo));
      // نتجنّب أي طابع زمني في المستقبل.
      if (created.isAfter(now)) {
        created = created.subtract(const Duration(days: 1));
      }

      final itemCount = 1 + rand.nextInt(2);
      final used = <String>{};
      final items = <OrderItem>[];
      for (var k = 0; k < itemCount; k++) {
        final p = products[rand.nextInt(products.length)];
        if (!used.add(p.$1)) continue;
        items.add(OrderItem(
          productId: p.$1,
          name: p.$2,
          price: p.$3,
          quantity: 2 + rand.nextInt(10),
        ));
      }

      return Order(
        id: 'seed_$i',
        customerId: 'c${rand.nextInt(60)}',
        stationId: 'naqaa',
        stationName: 'محطة النقاء النموذجية',
        items: items,
        deliveryFee: rand.nextBool() ? 0.0 : 1.0,
        status: statusPool[rand.nextInt(statusPool.length)],
        addressLabel: 'المنزل',
        addressSummary: 'عمّان',
        createdAt: created,
      );
    }

    final list = <Order>[];
    var i = 0;
    for (var n = 0; n < 12; n++) list.add(make(i++, 0, 0)); // آخر 24 ساعة
    for (var n = 0; n < 40; n++) list.add(make(i++, 1, 7)); // آخر أسبوع
    for (var n = 0; n < 100; n++) list.add(make(i++, 8, 30)); // آخر شهر
    for (var n = 0; n < 120; n++) list.add(make(i++, 31, 365)); // آخر سنة
    return list;
  }
}
