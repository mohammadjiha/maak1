import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide Order;

import '../domain/order.dart';

abstract class OrderRepository {
  Future<String> place(Order order);

  /// طلبات عميل واحد، الأحدث أولاً.
  Stream<List<Order>> watchForCustomer(String customerId);

  Future<void> cancel(String orderId);

  Future<void> update(String orderId, Order order);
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

  @override
  Stream<List<Order>> watchForCustomer(String customerId) {
    return _orders
        .where('customerId', isEqualTo: customerId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => Order.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  @override
  Future<void> cancel(String orderId) {
    return _orders.doc(orderId).update({'status': OrderStatus.cancelled.name});
  }

  @override
  Future<void> update(String orderId, Order order) {
    return _orders.doc(orderId).update(order.toMap());
  }
}

/// نسخة في الذاكرة لتشغيل الواجهة بدون Firebase.
class DevOrderRepository implements OrderRepository {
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
}
