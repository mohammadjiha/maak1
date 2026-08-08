import 'package:flutter/foundation.dart';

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

  static OrderStatus fromId(String? id) {
    return values.firstWhere(
      (status) => status.name == id,
      orElse: () => OrderStatus.pending,
    );
  }
}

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
  wallet('محفظة Ma\'ak'),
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
    this.latitude,
    this.longitude,
    this.floorNumber,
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
    this.stationLat,
    this.stationLng,
  });

  final String id;

  /// رقم طلب ثابت وواضح (مثل MW-482013) يُولّد وقت الإنشاء.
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
      : 'MW-${id.length > 5 ? id.substring(id.length - 5).toUpperCase() : id.toUpperCase()}';

  /// نسخة من العنوان وقت الطلب، لا إشارة إليه: تعديل العميل لعنوانه
  /// لاحقاً يجب ألا يغيّر وجهة طلب سابق.
  final String addressLabel;
  final String addressSummary;
  final String addressPhone;
  final double? latitude;
  final double? longitude;

  final String? floorNumber;
  final double discount;
  final String note;

  /// طلب تجريبي أنشأه العميل للتجربة (يديره بنفسه، ولا يخضع لقيود الطلب الحقيقي).
  final bool isTest;
  final PaymentMethod paymentMethod;
  final DateTime? createdAt;

  final String? driverName;
  final String? driverPhone;
  final String? driverCarType;
  final double? driverRating;
  final String? driverImageUrl;
  final double? driverLat;
  final double? driverLng;
  
  final double? stationLat;
  final double? stationLng;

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
    double? latitude,
    double? longitude,
    String? floorNumber,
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
    double? stationLat,
    double? stationLng,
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
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      floorNumber: floorNumber ?? this.floorNumber,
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
      stationLat: stationLat ?? this.stationLat,
      stationLng: stationLng ?? this.stationLng,
    );
  }

  double get subtotal =>
      items.fold<double>(0, (sum, item) => sum + item.total);

  double get total => subtotal + deliveryFee - discount;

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
        if (latitude != null && longitude != null)
          'location': {'lat': latitude, 'lng': longitude},
        if (floorNumber != null && floorNumber!.isNotEmpty)
          'floorNumber': floorNumber,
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
          'driverLocation': {'lat': driverLat, 'lng': driverLng},
        if (stationLat != null && stationLng != null)
          'stationLocation': {'lat': stationLat, 'lng': stationLng},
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
      latitude: (location?['lat'] as num?)?.toDouble(),
      longitude: (location?['lng'] as num?)?.toDouble(),
      floorNumber: map['floorNumber'] as String?,
      discount: (map['discount'] as num?)?.toDouble() ?? 0.0,
      note: map['note'] as String? ?? '',
      isTest: map['isTest'] as bool? ?? false,
      paymentMethod: PaymentMethod.fromId(map['paymentMethod'] as String?),
      createdAt: DateTime.tryParse(map['createdAt'] as String? ?? ''),
      driverName: map['driverName'] as String?,
      driverPhone: map['driverPhone'] as String?,
      driverCarType: map['driverCarType'] as String?,
      driverRating: (map['driverRating'] as num?)?.toDouble(),
      driverImageUrl: map['driverImageUrl'] as String?,
      driverLat: ((map['driverLocation'] as Map?)?['lat'] as num?)?.toDouble(),
      driverLng: ((map['driverLocation'] as Map?)?['lng'] as num?)?.toDouble(),
      stationLat: ((map['stationLocation'] as Map?)?['lat'] as num?)?.toDouble(),
      stationLng: ((map['stationLocation'] as Map?)?['lng'] as num?)?.toDouble(),
    );
  }
}
