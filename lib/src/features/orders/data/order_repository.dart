import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart' hide Order;

import '../domain/order.dart';
import '../../../core/data/safe_read.dart';

abstract class OrderRepository {
  /// ينشئ الطلب ويعيد معرّفه بعد تأكيد الخادم فقط.
  ///
  /// إن حمل [order] معرّفاً (مفتاح المحاولة) فإعادة الإرسال بنفس المعرّف بعد
  /// انقطاع الشبكة لا تنشئ طلباً ثانياً: إن كان الطلب الأول قد وصل نعيد
  /// معرّفه كما هو.
  Future<String> place(Order order);

  /// معرّف جديد لطلب لم يُرسل بعد (مفتاح محاولة الإرسال).
  String newOrderId();

  /// هل وصل الطلب [orderId] للخادم؟ يقرأ من الخادم لا من كاش الجهاز، ليعرف
  /// التطبيق أن محاولة سابقة انقطع ردّها نجحت فعلاً.
  Future<bool> existsOnServer(String orderId);

  /// طلبات عميل واحد، الأحدث أولاً.
  Stream<List<Order>> watchForCustomer(String customerId);

  /// طلبات محطة واحدة، الأحدث أولاً — تُستخدم في لوحة صاحب المحطة وتحليلاتها.
  Stream<List<Order>> watchForStation(String stationId);

  /// يتابع طلباً واحداً لحظياً — للتتبّع الحيّ (موقع السائق والحالة).
  Stream<Order?> watchOne(String orderId);

  /// طلبات المحطة المسندة لمندوب واحد (لحسابه) — الأحدث أولاً.
  Stream<List<Order>> watchForDriver(String stationId, String driverId);

  /// صاحب المحطة يسند الطلب لمندوب، أو يلغي الإسناد ([driverId] فارغ).
  /// داخل معاملة: الطلب مقبول ولم ينتهِ. تبديل المندوب يمسح موقع وحجز
  /// السابق فلا يبقى له أثر عند العميل.
  Future<void> assign(String orderId,
      {required String driverId, String driverName = '', String driverPhone = ''});

  /// المندوب/المحطة: تعذّر التوصيل — يعود الطلب «جاهز» للمحطة مع السبب.
  Future<void> reportDeliveryIssue(String orderId, String reason);

  /// يحدّث موقع السائق أثناء التوصيل — يبثّه صاحب المحطة/السائق.
  /// [speed] بالمتر/ثانية و[heading] بالدرجات (0 = شمال) إن توفّرا، ليقدّر
  /// المستقبِل موضع المركبة الآن بين التحديثات.
  Future<void> updateDriverLocation(String orderId, double lat, double lng,
      {double? speed, double? heading});

  /// يحجز توصيل الطلب لهذا الجهاز فيمنع بثّ جهاز آخر. يعيد true إن نجح الحجز
  /// (لا جهاز آخر يحجزه)، وfalse إن كان محجوزاً من جهاز مختلف.
  Future<bool> claimDelivery(String orderId, String deviceId);

  /// يحرّر حجز التوصيل إن كان هذا الجهاز هو الحاجز.
  Future<void> releaseDelivery(String orderId, String deviceId);

  /// نبض الجهاز الحاجز: يُبقي الحجز حيّاً حتى لو كان المندوب واقفاً.
  /// حجز بلا نبض لأكثر من [kDeliveryLockTtl] يُعتبر منتهياً.
  Future<void> heartbeat(String orderId);

  /// في الجولة المجمّعة: عدد التوصيلات قبل هذا الطلب (لعرضه للعميل).
  Future<void> updateTripPosition(String orderId, int stopsBefore);

  /// يلغي الطلب مع تسجيل من ألغاه وسببه في سجل الحالات.
  /// [by]: customer أو station أو system.
  Future<void> cancel(String orderId, {required String by, String? reason});

  /// ينهي الطلب كـ«تم التوصيل» مع تسجيل من أكّد: customer أو station.
  /// [cashReceived]: أكّد المندوب أو المحطة استلام المبلغ نقداً مع التسليم.
  Future<void> markDelivered(String orderId,
      {required String by, bool cashReceived = false});

  /// يسجّل استلام النقد لطلب سُلّم فعلاً. [by]: driver أو station.
  Future<void> confirmCash(String orderId, {required String by});

  Future<void> update(String orderId, Order order);

  /// يحدّث حالة الطلب فقط — يستخدمه صاحب المحطة (قبول/جاهز/في الطريق/وصل)
  /// والعميل (تأكيد التوصيل).
  Future<void> updateStatus(String orderId, OrderStatus status);
}

/// يرفض انتقالاً غير مسموح من [current] إلى [next] برسالة مفهومة. الحالة
/// الحالية تُقرأ لحظة الكتابة، فالخطأ هنا يعني أن أحداً سبقنا إلى الطلب.
void checkTransition(OrderStatus current, OrderStatus next,
    {Set<OrderStatus>? from}) {
  if ((from ?? next.allowedFrom).contains(current)) return;
  if (next == OrderStatus.cancelled && current == OrderStatus.preparing) {
    // الحالة الأشيع عند العميل: المحطة قبلت في نفس اللحظة.
    throw Exception('المحطة قبلت طلبك للتو، فما عاد ممكناً إلغاؤه من '
        'التطبيق. تواصل مع المحطة إن احتجت.');
  }
  throw Exception('تغيّرت حالة الطلب للتو إلى «${current.label}» '
      '(ربما من جهاز آخر)، فلم يُنفَّذ الإجراء.');
}

class FirestoreOrderRepository implements OrderRepository {
  FirestoreOrderRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _orders =>
      _firestore.collection('orders');

  @override
  String newOrderId() => _orders.doc().id;

  @override
  Future<bool> existsOnServer(String orderId) async {
    final snap = await _orders
        .doc(orderId)
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 15));
    return snap.exists;
  }

  @override
  Future<String> place(Order order) async {
    final ref = order.id.isEmpty ? _orders.doc() : _orders.doc(order.id);
    // معاملة لا كتابة عادية: الكتابة العادية بلا إنترنت تُحفظ في ذاكرة الجهاز
    // وتُرسل لاحقاً دون علم العميل (فيعيد الطلب فيتكرّر)، بينما المعاملة
    // تفشل بوضوح بلا اتصال ولا تنجح إلا بتأكيد الخادم.
    await _firestore.runTransaction((tx) async {
      final snap = await tx.get(ref);
      // إعادة محاولة لطلب وصل فعلاً (انقطع الرد لا الطلب): لا نكرّره.
      if (snap.exists) return;
      tx.set(ref, {
        ...order.toMap(),
        // وقت الخادم للترتيب والفلترة بدل ساعة جهاز العميل.
        'serverCreatedAt': FieldValue.serverTimestamp(),
      });
    }, timeout: const Duration(seconds: 20));
    return ref.id;
  }

  /// تغيير حالة مع توقيت وسجل وحقول إضافية في كتابة واحدة.
  ///
  /// داخل معاملة تتحقق من الحالة الحالية أولاً: إن سبق جهازٌ آخر (مندوب
  /// ثانٍ، أو العميل بإلغائه) وغيّر الحالة، نرفض بدل الكتابة فوقه.
  Future<void> _changeStatus(String orderId, OrderStatus status,
      [Map<String, dynamic> extra = const {}, Set<OrderStatus>? from]) {
    final ref = _orders.doc(orderId);
    return _firestore.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw Exception('الطلب غير موجود أو تم حذفه.');
      final current = OrderStatus.fromId(readAs<String>(snap.data()?['status']));
      checkTransition(current, status, from: from);
      final nowIso = DateTime.now().toUtc().toIso8601String();
      tx.update(ref, {
        'status': status.name,
        'statusUpdatedAt': nowIso,
        'statusHistory': FieldValue.arrayUnion([
          {'status': status.name, 'at': nowIso},
        ]),
        // انتهى الطلب (تسليم/إلغاء): ينتهي معه وصول العميل لموقع المندوب، فلا
        // يبقى آخر موقع له محفوظاً في طلب منتهٍ.
        if (!status.isOpen) 'driverLocation': FieldValue.delete(),
        ...extra,
      });
    });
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
  Stream<List<Order>> watchForDriver(String stationId, String driverId) {
    // المحطة والمندوب معاً: القواعد تتحقق من أن المندوب مفعّل في هذه المحطة.
    return _orders
        .where('stationId', isEqualTo: stationId)
        .where('assignedDriverId', isEqualTo: driverId)
        .snapshots()
        .map(_sortedByNewest);
  }

  @override
  Future<void> assign(String orderId,
      {required String driverId,
      String driverName = '',
      String driverPhone = ''}) {
    final ref = _orders.doc(orderId);
    return _firestore.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw Exception('الطلب غير موجود أو تم حذفه.');
      checkAssignable(OrderStatus.fromId(readAs<String>(snap.data()?['status'])));
      if ((readAs<String>(snap.data()?['assignedDriverId']) ?? '') == driverId) {
        return; // نفس المندوب: لا شيء يتغيّر.
      }
      tx.update(ref, {
        'assignedDriverId': driverId,
        'assignedDriverName': driverName,
        'assignedAt': FieldValue.serverTimestamp(),
        if (driverId.isNotEmpty) ...{
          'driverName': driverName,
          'driverPhone': driverPhone,
        } else ...{
          // إلغاء الإسناد: المحطة توصّله بنفسها، فلا يبقى اسم المندوب السابق
          // ورقمه ظاهرين للعميل (الاتصال يذهب لرقم المحطة).
          'driverName': 'مندوب ${snap.data()?['stationName'] ?? ''}'.trim(),
          'driverPhone': '',
        },
        'driverLocation': FieldValue.delete(),
        'driverDeviceId': '',
        'tripStopsBefore': 0,
      });
    });
  }

  @override
  Future<void> reportDeliveryIssue(String orderId, String reason) =>
      _changeStatus(
        orderId,
        OrderStatus.ready,
        {'deliveryIssue': reason, 'driverDeviceId': ''},
        const {OrderStatus.onTheWay, OrderStatus.arrived},
      );

  @override
  Future<void> updateDriverLocation(String orderId, double lat, double lng,
      {double? speed, double? heading}) {
    return _orders.doc(orderId).update({
      'driverLocation': {
        'lat': lat,
        'lng': lng,
        if (speed != null && speed >= 0) 'speed': speed,
        if (heading != null && heading >= 0) 'heading': heading,
      },
      // وقت الخادم لآخر موقع: يكشف للعميل انقطاع إشارة المندوب، ويُعدّ نبضاً
      // يُبقي الحجز حيّاً.
      'driverLocationAt': FieldValue.serverTimestamp(),
      'driverDeviceAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<bool> claimDelivery(String orderId, String deviceId) {
    final ref = _orders.doc(orderId);
    return _firestore.runTransaction<bool>((tx) async {
      final snap = await tx.get(ref);
      final data = snap.data() ?? const <String, dynamic>{};
      final current = readAs<String>(data['driverDeviceId']) ?? '';
      final at = readAs<Timestamp>(data['driverDeviceAt'])?.toDate();
      // الحجز ساري فقط إن كان من جهاز آخر وتلقّى نبضاً مؤخراً.
      final stale =
          at == null || DateTime.now().difference(at) > kDeliveryLockTtl;
      if (current.isNotEmpty && current != deviceId && !stale) return false;
      tx.set(
        ref,
        {
          'driverDeviceId': deviceId,
          'driverDeviceAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      return true;
    });
  }

  @override
  Future<void> heartbeat(String orderId) {
    return _orders
        .doc(orderId)
        .update({'driverDeviceAt': FieldValue.serverTimestamp()});
  }

  @override
  Future<void> updateTripPosition(String orderId, int stopsBefore) {
    return _orders.doc(orderId).update({
      'tripStopsBefore': stopsBefore,
      // عميل قبله توصيلات لا يرى موقع المندوب (وهو عند بيوت غيره)، فيُمسح
      // آخر موقع كُتب له حين كان التالي.
      if (stopsBefore > 0) 'driverLocation': FieldValue.delete(),
    });
  }

  @override
  Future<void> releaseDelivery(String orderId, String deviceId) {
    final ref = _orders.doc(orderId);
    return _firestore.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final current = readAs<String>(snap.data()?['driverDeviceId']) ?? '';
      if (current == deviceId) {
        tx.set(ref, {'driverDeviceId': ''}, SetOptions(merge: true));
      }
    });
  }

  @override
  Future<void> cancel(String orderId, {required String by, String? reason}) {
    return _changeStatus(
      orderId,
      OrderStatus.cancelled,
      {
        'cancelledBy': by,
        if (reason != null && reason.isNotEmpty) 'cancelReason': reason,
      },
      // العميل يلغي قبل القبول فقط.
      by == 'customer' ? const {OrderStatus.pending} : null,
    );
  }

  @override
  Future<void> markDelivered(String orderId,
      {required String by, bool cashReceived = false}) {
    return _changeStatus(orderId, OrderStatus.delivered, {
      'deliveredBy': by,
      if (cashReceived) ..._cashFields(by),
    });
  }

  @override
  Future<void> confirmCash(String orderId, {required String by}) =>
      _orders.doc(orderId).update(_cashFields(by));

  Map<String, Object> _cashFields(String by) => {
        'cashConfirmedBy': by,
        'cashConfirmedAt': FieldValue.serverTimestamp(),
      };

  @override
  Future<void> update(String orderId, Order order) {
    // تعديل العميل لطلبه المعلّق: الحقول القابلة للتعديل فقط (القواعد ترفض
    // غيرها)، فلا تُعاد كتابة الحالة أو وقت الإنشاء أو بيانات التوصيل.
    final map = order.toMap();
    return _orders.doc(orderId).update({
      for (final key in kOrderEditableFields)
        if (map.containsKey(key)) key: map[key],
      if (!map.containsKey('floorNumber')) 'floorNumber': FieldValue.delete(),
      if (!map.containsKey('floorFee')) 'floorFee': FieldValue.delete(),
      if (!map.containsKey('floorFeeProductId'))
        'floorFeeProductId': FieldValue.delete(),
      if (!map.containsKey('addressLandmark'))
        'addressLandmark': FieldValue.delete(),
    });
  }

  @override
  Future<void> updateStatus(String orderId, OrderStatus status) =>
      // نُلحق الحدث بسجل الحالات ليبقى تاريخ الطلب كاملاً.
      _changeStatus(orderId, status);
}

/// يرفض الإسناد لطلب لم يُقبل بعد أو انتهى.
void checkAssignable(OrderStatus status) {
  if (status == OrderStatus.pending) {
    throw Exception('اقبل الطلب أولاً ثم أسنده لمندوب.');
  }
  if (!status.isOpen) {
    throw Exception('الطلب «${status.label}»، فلا يُسند لمندوب.');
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
  String newOrderId() => 'o${_nextId++}';

  @override
  Future<bool> existsOnServer(String orderId) async =>
      _findOrNull(orderId) != null;

  @override
  Future<String> place(Order order) async {
    if (order.id.isNotEmpty && _findOrNull(order.id) != null) return order.id;
    final id = order.id.isNotEmpty ? order.id : 'o${_nextId++}';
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
  Future<void> updateDriverLocation(String orderId, double lat, double lng,
      {double? speed, double? heading}) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;
    _orders[index] = _orders[index].copyWith(
        driverLat: lat,
        driverLng: lng,
        driverSpeed: speed,
        driverHeading: heading,
        driverLocationAt: DateTime.now());
    _emit();
  }

  @override
  Stream<List<Order>> watchForDriver(String stationId, String driverId) async* {
    List<Order> mine(List<Order> all) => [
          for (final o in all)
            if (o.stationId == stationId && o.assignedDriverId == driverId) o,
        ];
    yield mine(_orders);
    yield* _controller.stream.map(mine);
  }

  @override
  Future<void> assign(String orderId,
      {required String driverId,
      String driverName = '',
      String driverPhone = ''}) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) throw Exception('الطلب غير موجود أو تم حذفه.');
    final current = _orders[index];
    checkAssignable(current.status);
    final map = current.toMap()
      ..remove('driverLocation')
      ..['assignedDriverId'] = driverId
      ..['assignedDriverName'] = driverName
      ..['tripStopsBefore'] = 0;
    if (driverId.isNotEmpty) {
      map['driverName'] = driverName;
      map['driverPhone'] = driverPhone;
    } else {
      map['driverName'] = 'مندوب ${current.stationName}'.trim();
      map['driverPhone'] = '';
    }
    _orders[index] = Order.fromMap(orderId, map);
    _emit();
  }

  @override
  Future<void> reportDeliveryIssue(String orderId, String reason) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;
    final current = _orders[index];
    checkTransition(current.status, OrderStatus.ready,
        from: const {OrderStatus.onTheWay, OrderStatus.arrived});
    _orders[index] = current.copyWith(
      status: OrderStatus.ready,
      deliveryIssue: reason,
      statusHistory: [
        ...current.statusHistory,
        OrderStatusEvent(status: OrderStatus.ready, at: DateTime.now()),
      ],
    );
    _emit();
  }

  @override
  Future<void> heartbeat(String orderId) async {}

  @override
  Future<void> updateTripPosition(String orderId, int stopsBefore) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;
    _orders[index] = _orders[index].copyWith(tripStopsBefore: stopsBefore);
    _emit();
  }

  // في وضع التطوير (جهاز واحد) الحجز ينجح دائماً.
  @override
  Future<bool> claimDelivery(String orderId, String deviceId) async => true;

  @override
  Future<void> releaseDelivery(String orderId, String deviceId) async {}

  @override
  Future<void> cancel(String orderId,
      {required String by, String? reason}) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;
    final current = _orders[index];
    checkTransition(current.status, OrderStatus.cancelled,
        from: by == 'customer' ? const {OrderStatus.pending} : null);
    _orders[index] = current.copyWith(
      status: OrderStatus.cancelled,
      cancelledBy: by,
      cancelReason: reason,
      statusHistory: [
        ...current.statusHistory,
        OrderStatusEvent(status: OrderStatus.cancelled, at: DateTime.now()),
      ],
    );
    _emit();
  }

  @override
  Future<void> confirmCash(String orderId, {required String by}) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;
    if (!_orders[index].cashPending) throw Exception('لا نقد بانتظار التأكيد.');
    _orders[index] = _orders[index].copyWith(cashConfirmedBy: by);
    _emit();
  }

  @override
  Future<void> markDelivered(String orderId,
      {required String by, bool cashReceived = false}) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;
    final current = _orders[index];
    checkTransition(current.status, OrderStatus.delivered);
    _orders[index] = current.copyWith(
      status: OrderStatus.delivered,
      deliveredBy: by,
      cashConfirmedBy: cashReceived ? by : null,
      statusHistory: [
        ...current.statusHistory,
        OrderStatusEvent(status: OrderStatus.delivered, at: DateTime.now()),
      ],
    );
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
    checkTransition(current.status, status);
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
    // آخر 24 ساعة، آخر أسبوع، آخر شهر، آخر سنة.
    for (final (count, from, to) in const [
      (12, 0, 0),
      (40, 1, 7),
      (100, 8, 30),
      (120, 31, 365),
    ]) {
      for (var n = 0; n < count; n++) {
        list.add(make(i++, from, to));
      }
    }
    return list;
  }
}
