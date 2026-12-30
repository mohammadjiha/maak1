import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../stations/domain/product.dart';

/// مراحل الطلب كما يراها العميل وصاحب المحطة.
enum OrderStatus {
  pending('قيد المراجعة'),
  preparing('قيد التجهيز'),
  ready('جاهز'),
  onTheWay('في الطريق'),
  arrived('وصل'),
  delivered('تم التوصيل'),
  cancelled('ملغى');

  const OrderStatus(this.label);

  final String label;

  /// الطلب ما يزال جارياً (لم يُوصَّل ولم يُلغَ).
  bool get isOpen => this != delivered && this != cancelled;

  /// موضع الحالة في شريط المراحل ذي الخمس خطوات:
  /// تم الطلب ← قيد التجهيز ← جاهز ← في الطريق ← تم التوصيل.
  int get stepIndex => switch (this) {
        OrderStatus.pending => 0,
        OrderStatus.preparing => 1,
        OrderStatus.ready => 2,
        OrderStatus.onTheWay => 3,
        OrderStatus.arrived => 3,
        OrderStatus.delivered => 4,
        OrderStatus.cancelled => 0,
      };

  /// الحالات التي يجوز الانتقال منها إلى هذه الحالة. يُتحقَّق منها لحظة
  /// الكتابة فلا يُعاد إحياء طلب ملغى أو يُخرج للتوصيل مرتين حين يضغط جهازان
  /// (أو العميل والمحطة) في نفس اللحظة.
  Set<OrderStatus> get allowedFrom => switch (this) {
        OrderStatus.pending => const {},
        OrderStatus.preparing => const {OrderStatus.pending},
        // من «في الطريق» أو «وصل» = تعذّر التوصيل: يعود الطلب للمحطة بالسبب.
        OrderStatus.ready => const {
            OrderStatus.preparing,
            OrderStatus.onTheWay,
            OrderStatus.arrived,
          },
        OrderStatus.onTheWay => const {OrderStatus.ready},
        OrderStatus.arrived => const {OrderStatus.onTheWay},
        OrderStatus.delivered => const {OrderStatus.arrived},
        OrderStatus.cancelled => const {
            OrderStatus.pending,
            OrderStatus.preparing,
            OrderStatus.ready,
            OrderStatus.onTheWay,
            OrderStatus.arrived,
          },
      };

  static OrderStatus fromId(String? id) {
    return values.firstWhere(
      (status) => status.name == id,
      orElse: () => OrderStatus.pending,
    );
  }
}

/// حقول الطلب التي يعدّلها العميل قبل قبوله (نفس orderEditKeys في قواعد
/// Firestore). رسوم التوصيل تبقى كما كانت وقت الطلب.
const kOrderEditableFields = <String>[
  'items',
  'subtotal',
  'total',
  'addressLabel',
  'addressSummary',
  'addressPhone',
  'addressLandmark',
  'location',
  'floorNumber',
  'floorFee',
  'floorFeeProductId',
  'note',
  'paymentMethod',
  'editedAt',
];

/// رسوم الطابق للطلب: مرة واحدة، أعلى رسوم بين المنتجات التي تدعم التوصيل
/// للطابق. null = لا منتج في الطلب يدعمه، فلا يُعرض الخيار.
({String productId, double fee})? floorQuote(Iterable<Product> products) {
  ({String productId, double fee})? best;
  for (final p in products) {
    if (!p.floorDeliveryAvailable) continue;
    if (best == null || p.floorDeliveryFee > best.fee) {
      best = (productId: p.id, fee: p.floorDeliveryFee);
    }
  }
  return best;
}

/// مدة صلاحية حجز التوصيل بلا نبض: بعدها يستطيع جهاز آخر استلام الطلب
/// (مثلاً إن انطفأ جهاز المندوب أو أُغلق التطبيق فجأة).
const kDeliveryLockTtl = Duration(minutes: 3);

/// يولّد رقم طلب مقروءاً وفريداً عملياً: GH-يوم شهر سنة-٤ رموز عشوائية
/// (مثل GH-261009-K7QX). الرموز بلا أحرف ملتبسة (O/0، I/1). احتمال التكرار
/// في اليوم الواحد ~1 من 600 ألف لكل طلبين.
String generateOrderNumber([DateTime? now]) {
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final rnd = Random.secure();
  final t = now ?? DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final day = '${two(t.year % 100)}${two(t.month)}${two(t.day)}';
  final code = List.generate(4, (_) => alphabet[rnd.nextInt(alphabet.length)])
      .join();
  return 'GH-$day-$code';
}

/// أسباب إلغاء جاهزة لصاحب المحطة (تظهر للعميل).
const kStationCancelReasons = [
  'الكمية غير متوفرة حالياً',
  'العنوان خارج منطقة التوصيل',
  'المحطة مشغولة أو مغلقة الآن',
  'تعذّر الوصول للعميل أو التواصل معه',
  'العميل رفض استلام الطلب',
  'سبب آخر',
];

/// أسماء الخطوات الخمس المعروضة في شريط مراحل الطلب.
const kOrderStepLabels = [
  'تم الطلب',
  'قيد التجهيز',
  'جاهز',
  'في الطريق',
  'تم التوصيل',
];

/// حدث في سجل حالة الطلب: أي حالة وفي أي وقت — للرجوع للتفاصيل عند أي مشكلة.
@immutable
class OrderStatusEvent {
  const OrderStatusEvent({required this.status, this.at});

  final OrderStatus status;
  final DateTime? at;

  Map<String, dynamic> toMap() => {
        'status': status.name,
        'at': (at ?? DateTime.now().toUtc()).toIso8601String(),
      };

  factory OrderStatusEvent.fromMap(Map<String, dynamic> map) =>
      OrderStatusEvent(
        status: OrderStatus.fromId(map['status'] as String?),
        at: DateTime.tryParse(map['at'] as String? ?? ''),
      );
}

/// طريقة الدفع المختارة
enum PaymentMethod {
  cash('الدفع نقداً عند الاستلام'),
  pos('بطاقة عند الاستلام (POS)'),
  wallet('محفظة غيث'),
  online('إضافة بطاقة جديدة');

  const PaymentMethod(this.label);

  final String label;

  static PaymentMethod fromId(String? id) {
    return values.firstWhere(
      (m) => m.name == id,
      orElse: () => PaymentMethod.cash,
    );
  }
}

/// صنف داخل الطلب.
///
/// نُثبّت الاسم والسعر وقت الطلب بدل الإشارة إلى المنتج، فتغيير صاحب
/// المحطة لسعره لاحقاً لا يعيد كتابة تاريخ الطلبات.
@immutable
class OrderItem {
  const OrderItem({
    required this.productId,
    required this.name,
    required this.price,
    required this.quantity,
  });

  final String productId;
  final String name;
  final double price;
  final int quantity;

  double get total => price * quantity;

  Map<String, dynamic> toMap() => {
        'productId': productId,
        'name': name,
        'price': price,
        'quantity': quantity,
      };

  factory OrderItem.fromMap(Map<String, dynamic> map) => OrderItem(
        productId: map['productId'] as String? ?? '',
        name: map['name'] as String? ?? '',
        price: (map['price'] as num?)?.toDouble() ?? 0,
        quantity: (map['quantity'] as num?)?.toInt() ?? 0,
      );
}

@immutable
class Order {
  const Order({
    required this.id,
    this.orderNumber = '',
    required this.customerId,
    this.customerName = '',
    required this.stationId,
    required this.stationName,
    required this.items,
    this.statusHistory = const [],
    required this.deliveryFee,
    required this.status,
    required this.addressLabel,
    required this.addressSummary,
    this.addressPhone = '',
    this.addressLandmark = '',
    this.latitude,
    this.longitude,
    this.floorNumber,
    this.floorFee = 0.0,
    this.floorFeeProductId = '',
    this.discount = 0.0,
    this.note = '',
    this.isTest = false,
    this.paymentMethod = PaymentMethod.cash,
    this.createdAt,
    this.driverName,
    this.driverPhone,
    this.driverCarType,
    this.driverRating,
    this.driverImageUrl,
    this.driverLat,
    this.driverLng,
    this.driverSpeed,
    this.driverHeading,
    this.stationLat,
    this.stationLng,
    this.cancelReason,
    this.cancelledBy,
    this.deliveredBy,
    this.driverLocationAt,
    this.tripStopsBefore = 0,
    this.driverDeviceId = '',
    this.driverDeviceAt,
    this.editedAt,
    this.assignedDriverId = '',
    this.assignedDriverName = '',
    this.deliveryIssue = '',
    this.commissionRate,
    this.commissionAmount,
  });

  final String id;

  /// لقطة العمولة وقت التسليم، يكتبها الخادم وحده (دالة snapshotCommission)
  /// ولا يكتبها أي تطبيق: النسبة المطبّقة يومها ومبلغها. null = طلب سُلّم
  /// قبل هذه اللقطة، فتُحسب عمولته بالنسبة الحالية (انظر orderCommission).
  final double? commissionRate;
  final double? commissionAmount;

  /// رقم طلب ثابت وواضح (مثل GH-261009-K7QX) يُولّد وقت الإنشاء.
  final String orderNumber;
  final String customerId;

  /// اسم العميل وقت الطلب، ليظهر لصاحب المحطة.
  final String customerName;
  final String stationId;

  /// اسم المحطة وقت الطلب، فلا يختفي إن غيّرت اسمها.
  final String stationName;

  final List<OrderItem> items;

  /// سجل انتقالات الحالة بتوقيتاتها — للرجوع لتاريخ الطلب عند أي مشكلة.
  final List<OrderStatusEvent> statusHistory;
  final double deliveryFee;
  final OrderStatus status;

  /// رقم للعرض: الرقم الثابت إن وُجد، وإلا مشتق من المعرّف.
  String get displayNumber => orderNumber.isNotEmpty
      ? orderNumber
      : 'GH-${id.length > 5 ? id.substring(id.length - 5).toUpperCase() : id.toUpperCase()}';

  /// نسخة من العنوان وقت الطلب، لا إشارة إليه: تعديل العميل لعنوانه
  /// لاحقاً يجب ألا يغيّر وجهة طلب سابق.
  final String addressLabel;
  final String addressSummary;
  final String addressPhone;

  /// علامة مميزة تساعد المندوب («بجانب المسجد»).
  final String addressLandmark;
  final double? latitude;
  final double? longitude;

  final String? floorNumber;

  /// رسوم التوصيل للطابق: تُحسب مرة واحدة للطلب، وهي أعلى رسوم طابق بين
  /// أصناف السلة التي تدعمه ([floorFeeProductId] = المنتج صاحب هذه الرسوم).
  /// صفر بلا توصيل للطابق.
  final double floorFee;
  final String floorFeeProductId;
  final double discount;
  final String note;

  /// طلب تجريبي أنشأه العميل للتجربة (يديره بنفسه، ولا يخضع لقيود الطلب الحقيقي).
  final bool isTest;
  final PaymentMethod paymentMethod;
  final DateTime? createdAt;

  /// وقت انتهاء الطلب (تسليمه أو إلغاؤه) من سجل الحالة، وإلا وقت إنشائه.
  DateTime? get finishedAt {
    for (final e in statusHistory.reversed) {
      if (e.status == status && e.at != null) return e.at;
    }
    return createdAt;
  }

  final String? driverName;
  final String? driverPhone;
  final String? driverCarType;
  final double? driverRating;
  final String? driverImageUrl;
  final double? driverLat;
  final double? driverLng;

  /// سرعة المندوب (م/ث) واتجاهه (درجات من الشمال) مع آخر موقع، إن توفّرا.
  final double? driverSpeed;
  final double? driverHeading;
  
  final double? stationLat;
  final double? stationLng;

  /// سبب الإلغاء كما اختاره من ألغى (يظهر للطرف الآخر).
  final String? cancelReason;

  /// من ألغى الطلب: customer أو station أو system (إلغاء تلقائي).
  final String? cancelledBy;

  /// من أنهى الطلب: customer (تأكيد الاستلام) أو station (تسليم يدوي) أو
  /// driver (المندوب المسند) أو admin.
  final String? deliveredBy;

  /// وقت آخر تحديث لموقع المندوب (من الخادم) — لكشف انقطاع إشارته.
  final DateTime? driverLocationAt;

  /// في جولة مجمّعة: عدد التوصيلات قبل هذا الطلب (0 = أنت التالي).
  final int tripStopsBefore;

  /// الجهاز الذي يحجز توصيل الطلب الآن (فارغ = لا أحد) وآخر نبض منه.
  final String driverDeviceId;
  final DateTime? driverDeviceAt;

  /// آخر تعديل من العميل قبل القبول — يُبلَّغ به صاحب المحطة.
  final DateTime? editedAt;

  /// المندوب المسند إليه التوصيل (حساب مستقل، فارغ = لا أحد بعد). وحده
  /// يرى الطلب من المندوبين، وتغييره يقطع وصول المندوب السابق.
  final String assignedDriverId;
  final String assignedDriverName;

  /// آخر سبب «تعذّر التوصيل» أبلغ عنه المندوب (عاد الطلب للمحطة).
  final String deliveryIssue;

  bool get isAssigned => assignedDriverId.isNotEmpty;

  /// هل يوصّل هذا الطلبَ جهازٌ آخر غير [deviceId] بحجز ما يزال حيّاً؟
  bool lockedByOther(String deviceId) {
    if (driverDeviceId.isEmpty || driverDeviceId == deviceId) return false;
    final at = driverDeviceAt;
    return at != null && DateTime.now().difference(at) <= kDeliveryLockTtl;
  }

  bool get cancelledByStation => cancelledBy == 'station';
  bool get cancelledByCustomer => cancelledBy == 'customer';
  bool get cancelledBySystem => cancelledBy == 'system';
  bool get cancelledByAdmin => cancelledBy == 'admin';

  Order copyWith({
    String? id,
    String? orderNumber,
    String? customerId,
    String? customerName,
    String? stationId,
    String? stationName,
    List<OrderItem>? items,
    List<OrderStatusEvent>? statusHistory,
    double? deliveryFee,
    OrderStatus? status,
    String? addressLabel,
    String? addressSummary,
    String? addressPhone,
    String? addressLandmark,
    double? latitude,
    double? longitude,
    String? floorNumber,
    double? floorFee,
    String? floorFeeProductId,
    double? discount,
    String? note,
    PaymentMethod? paymentMethod,
    DateTime? createdAt,
    String? driverName,
    String? driverPhone,
    String? driverCarType,
    double? driverRating,
    String? driverImageUrl,
    double? driverLat,
    double? driverLng,
    double? driverSpeed,
    double? driverHeading,
    double? stationLat,
    double? stationLng,
    String? cancelReason,
    String? cancelledBy,
    String? deliveredBy,
    DateTime? driverLocationAt,
    int? tripStopsBefore,
    DateTime? editedAt,
    String? assignedDriverId,
    String? assignedDriverName,
    String? deliveryIssue,
  }) {
    return Order(
      id: id ?? this.id,
      orderNumber: orderNumber ?? this.orderNumber,
      customerId: customerId ?? this.customerId,
      customerName: customerName ?? this.customerName,
      stationId: stationId ?? this.stationId,
      stationName: stationName ?? this.stationName,
      items: items ?? this.items,
      statusHistory: statusHistory ?? this.statusHistory,
      deliveryFee: deliveryFee ?? this.deliveryFee,
      status: status ?? this.status,
      addressLabel: addressLabel ?? this.addressLabel,
      addressSummary: addressSummary ?? this.addressSummary,
      addressPhone: addressPhone ?? this.addressPhone,
      addressLandmark: addressLandmark ?? this.addressLandmark,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      floorNumber: floorNumber ?? this.floorNumber,
      floorFee: floorFee ?? this.floorFee,
      floorFeeProductId: floorFeeProductId ?? this.floorFeeProductId,
      discount: discount ?? this.discount,
      note: note ?? this.note,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      createdAt: createdAt ?? this.createdAt,
      driverName: driverName ?? this.driverName,
      driverPhone: driverPhone ?? this.driverPhone,
      driverCarType: driverCarType ?? this.driverCarType,
      driverRating: driverRating ?? this.driverRating,
      driverImageUrl: driverImageUrl ?? this.driverImageUrl,
      driverLat: driverLat ?? this.driverLat,
      driverLng: driverLng ?? this.driverLng,
      driverSpeed: driverSpeed ?? this.driverSpeed,
      driverHeading: driverHeading ?? this.driverHeading,
      stationLat: stationLat ?? this.stationLat,
      stationLng: stationLng ?? this.stationLng,
      cancelReason: cancelReason ?? this.cancelReason,
      cancelledBy: cancelledBy ?? this.cancelledBy,
      deliveredBy: deliveredBy ?? this.deliveredBy,
      driverLocationAt: driverLocationAt ?? this.driverLocationAt,
      tripStopsBefore: tripStopsBefore ?? this.tripStopsBefore,
      driverDeviceId: driverDeviceId,
      driverDeviceAt: driverDeviceAt,
      editedAt: editedAt ?? this.editedAt,
      isTest: isTest,
      assignedDriverId: assignedDriverId ?? this.assignedDriverId,
      assignedDriverName: assignedDriverName ?? this.assignedDriverName,
      deliveryIssue: deliveryIssue ?? this.deliveryIssue,
      commissionRate: commissionRate,
      commissionAmount: commissionAmount,
    );
  }

  double get subtotal =>
      items.fold<double>(0, (sum, item) => sum + item.total);

  double get total => subtotal + deliveryFee + floorFee - discount;

  int get itemCount =>
      items.fold<int>(0, (sum, item) => sum + item.quantity);

  Map<String, dynamic> toMap() => {
        if (orderNumber.isNotEmpty) 'orderNumber': orderNumber,
        'customerId': customerId,
        if (customerName.isNotEmpty) 'customerName': customerName,
        'stationId': stationId,
        'stationName': stationName,
        'items': items.map((item) => item.toMap()).toList(),
        'statusHistory': statusHistory.map((e) => e.toMap()).toList(),
        'deliveryFee': deliveryFee,
        'subtotal': subtotal,
        'total': total,
        'status': status.name,
        'addressLabel': addressLabel,
        'addressSummary': addressSummary,
        'addressPhone': addressPhone,
        if (addressLandmark.isNotEmpty) 'addressLandmark': addressLandmark,
        if (latitude != null && longitude != null)
          'location': {'lat': latitude, 'lng': longitude},
        if (floorNumber != null && floorNumber!.isNotEmpty)
          'floorNumber': floorNumber,
        if (floorNumber != null &&
            floorNumber!.isNotEmpty &&
            floorFeeProductId.isNotEmpty) ...{
          'floorFee': floorFee,
          'floorFeeProductId': floorFeeProductId,
        },
        'discount': discount,
        'note': note,
        if (isTest) 'isTest': true,
        'paymentMethod': paymentMethod.name,
        'createdAt': (createdAt ?? DateTime.now().toUtc()).toIso8601String(),
        if (driverName != null) 'driverName': driverName,
        if (driverPhone != null) 'driverPhone': driverPhone,
        if (driverCarType != null) 'driverCarType': driverCarType,
        if (driverRating != null) 'driverRating': driverRating,
        if (driverImageUrl != null) 'driverImageUrl': driverImageUrl,
        if (driverLat != null && driverLng != null)
          'driverLocation': {
            'lat': driverLat,
            'lng': driverLng,
            if (driverSpeed != null) 'speed': driverSpeed,
            if (driverHeading != null) 'heading': driverHeading,
          },
        if (stationLat != null && stationLng != null)
          'stationLocation': {'lat': stationLat, 'lng': stationLng},
        if (cancelReason != null) 'cancelReason': cancelReason,
        if (cancelledBy != null) 'cancelledBy': cancelledBy,
        if (deliveredBy != null) 'deliveredBy': deliveredBy,
        if (editedAt != null) 'editedAt': editedAt!.toUtc().toIso8601String(),
      };

  factory Order.fromMap(String id, Map<String, dynamic> map) {
    final location = map['location'] as Map<String, dynamic>?;
    final rawItems = map['items'] as List<dynamic>? ?? const [];

    final rawHistory = map['statusHistory'] as List<dynamic>? ?? const [];

    return Order(
      id: id,
      orderNumber: map['orderNumber'] as String? ?? '',
      customerId: map['customerId'] as String? ?? '',
      customerName: map['customerName'] as String? ?? '',
      stationId: map['stationId'] as String? ?? '',
      stationName: map['stationName'] as String? ?? '',
      items: rawItems
          .map((item) => OrderItem.fromMap(item as Map<String, dynamic>))
          .toList(),
      statusHistory: rawHistory
          .map((e) => OrderStatusEvent.fromMap(e as Map<String, dynamic>))
          .toList(),
      deliveryFee: (map['deliveryFee'] as num?)?.toDouble() ?? 0,
      status: OrderStatus.fromId(map['status'] as String?),
      addressLabel: map['addressLabel'] as String? ?? '',
      addressSummary: map['addressSummary'] as String? ?? '',
      addressPhone: map['addressPhone'] as String? ?? '',
      addressLandmark: map['addressLandmark'] as String? ?? '',
      latitude: (location?['lat'] as num?)?.toDouble(),
      longitude: (location?['lng'] as num?)?.toDouble(),
      floorNumber: map['floorNumber'] as String?,
      floorFee: (map['floorFee'] as num?)?.toDouble() ?? 0.0,
      floorFeeProductId: map['floorFeeProductId'] as String? ?? '',
      discount: (map['discount'] as num?)?.toDouble() ?? 0.0,
      note: map['note'] as String? ?? '',
      isTest: map['isTest'] as bool? ?? false,
      paymentMethod: PaymentMethod.fromId(map['paymentMethod'] as String?),
      // وقت الخادم أدقّ من ساعة جهاز العميل؛ نرجع لنص الجهاز للطلبات القديمة.
      createdAt: _readTime(map['serverCreatedAt']) ??
          _readTime(map['createdAt']),
      driverName: map['driverName'] as String?,
      driverPhone: map['driverPhone'] as String?,
      driverCarType: map['driverCarType'] as String?,
      driverRating: (map['driverRating'] as num?)?.toDouble(),
      driverImageUrl: map['driverImageUrl'] as String?,
      driverLat: ((map['driverLocation'] as Map?)?['lat'] as num?)?.toDouble(),
      driverLng: ((map['driverLocation'] as Map?)?['lng'] as num?)?.toDouble(),
      driverSpeed:
          ((map['driverLocation'] as Map?)?['speed'] as num?)?.toDouble(),
      driverHeading:
          ((map['driverLocation'] as Map?)?['heading'] as num?)?.toDouble(),
      stationLat: ((map['stationLocation'] as Map?)?['lat'] as num?)?.toDouble(),
      stationLng: ((map['stationLocation'] as Map?)?['lng'] as num?)?.toDouble(),
      cancelReason: map['cancelReason'] as String?,
      cancelledBy: map['cancelledBy'] as String?,
      deliveredBy: map['deliveredBy'] as String?,
      driverLocationAt: _readTime(map['driverLocationAt']),
      tripStopsBefore: (map['tripStopsBefore'] as num?)?.toInt() ?? 0,
      driverDeviceId: map['driverDeviceId'] as String? ?? '',
      driverDeviceAt: _readTime(map['driverDeviceAt']),
      editedAt: _readTime(map['editedAt']),
      assignedDriverId: map['assignedDriverId'] as String? ?? '',
      assignedDriverName: map['assignedDriverName'] as String? ?? '',
      deliveryIssue: map['deliveryIssue'] as String? ?? '',
      commissionRate: _readFiniteNumber(map['commissionRate']),
      commissionAmount: _readFiniteNumber(map['commissionAmount']),
    );
  }
}

double? _readFiniteNumber(Object? value) =>
    value is num && value.isFinite ? value.toDouble() : null;

/// يقرأ وقتاً مخزّناً كنص ISO أو كـ Timestamp من Firestore (بدون استيراد
/// حزمة Firestore في طبقة النطاق).
DateTime? _readTime(Object? value) {
  if (value == null) return null;
  if (value is String) return DateTime.tryParse(value);
  if (value is DateTime) return value;
  try {
    return (value as dynamic).toDate() as DateTime;
  } catch (_) {
    return null;
  }
}
