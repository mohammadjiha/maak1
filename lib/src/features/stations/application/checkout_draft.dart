import 'package:flutter/foundation.dart';

import '../../orders/domain/order.dart';

/// مسودة إتمام طلب لمحطة واحدة (مفتاحها في التخزين: uid + معرّف المحطة).
///
/// الأصناف والكميات ليست هنا: هي السلة نفسها (محفوظة لكل محطة). هنا ما
/// اختاره العميل في شاشة الإتمام فقط. لا تحمل بيانات بطاقة: طريقة الدفع
/// اسمها فقط، والدفع الإلكتروني يطلب بياناته من جديد دائماً.
@immutable
class CheckoutDraft {
  const CheckoutDraft({
    this.floorDelivery = false,
    this.floorNumber = '',
    this.note = '',
    this.payment = PaymentMethod.cash,
    this.addressId = '',
    this.acceptedDeliveryFee,
  });

  final bool floorDelivery;
  final String floorNumber;
  final String note;
  final PaymentMethod payment;

  /// عنوان التوصيل المختار (للمطابقة فقط: العنوان نفسه يُقرأ من الحساب).
  final String addressId;

  /// رسوم التوصيل التي رآها العميل. إن تغيّرت عند العودة نعرض التغيير
  /// ونطلب موافقته قبل الطلب.
  final double? acceptedDeliveryFee;

  /// لا شيء يستحق الحفظ (كل الاختيارات افتراضية).
  bool get isEmpty =>
      !floorDelivery &&
      floorNumber.trim().isEmpty &&
      note.trim().isEmpty &&
      payment == PaymentMethod.cash;

  Map<String, Object?> toJson() => {
    'floorDelivery': floorDelivery,
    'floorNumber': floorNumber,
    'note': note,
    'payment': payment.name,
    'addressId': addressId,
    if (acceptedDeliveryFee != null) 'acceptedFee': acceptedDeliveryFee,
  };

  factory CheckoutDraft.fromJson(Map<String, Object?> json) {
    final fee = json['acceptedFee'];
    return CheckoutDraft(
      floorDelivery: json['floorDelivery'] == true,
      floorNumber: _str(json['floorNumber'], 10),
      note: _str(json['note'], 500),
      payment: PaymentMethod.fromId(json['payment'] as String?),
      addressId: _str(json['addressId'], 200),
      acceptedDeliveryFee: fee is num ? fee.toDouble() : null,
    );
  }

  static String _str(Object? v, int max) {
    if (v is! String) return '';
    return v.length > max ? v.substring(0, max) : v;
  }
}
