import 'package:flutter/material.dart';
import '../../../core/data/safe_read.dart';

/// نوع وسيلة الدفع.
enum PaymentKind {
  card('card', 'بطاقة', Icons.credit_card),
  bank('bank', 'تحويل بنكي', Icons.account_balance),
  wallet('wallet', 'محفظة', Icons.account_balance_wallet),
  cash('cash', 'نقداً عند الاستلام', Icons.payments);

  const PaymentKind(this.id, this.label, this.icon);
  final String id;
  final String label;
  final IconData icon;

  static PaymentKind fromId(String? id) =>
      values.firstWhere((k) => k.id == id, orElse: () => PaymentKind.card);
}

/// وسيلة دفع محفوظة للعميل.
@immutable
class PaymentMethodEntry {
  const PaymentMethodEntry({
    required this.id,
    required this.kind,
    required this.title,
    this.details = '',
    this.isDefault = false,
  });

  final String id;
  final PaymentKind kind;
  final String title;
  final String details;
  final bool isDefault;

  Map<String, dynamic> toMap() => {
        'kind': kind.id,
        'title': title,
        'details': details,
        'isDefault': isDefault,
      };

  factory PaymentMethodEntry.fromMap(String id, Map<String, dynamic> map) =>
      PaymentMethodEntry(
        id: id,
        kind: PaymentKind.fromId(readAs<String>(map['kind'])),
        title: readAs<String>(map['title']) ?? '',
        details: readAs<String>(map['details']) ?? '',
        isDefault: readAs<bool>(map['isDefault']) ?? false,
      );
}
