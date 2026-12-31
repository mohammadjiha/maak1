import 'package:flutter/foundation.dart';
import '../../../core/data/safe_read.dart';

/// نوع عملية المحفظة.
enum TxType {
  deposit('deposit', 'إضافة رصيد'),
  withdraw('withdraw', 'سحب');

  const TxType(this.id, this.label);
  final String id;
  final String label;

  static TxType fromId(String? id) =>
      values.firstWhere((t) => t.id == id, orElse: () => TxType.deposit);

  bool get isCredit => this == TxType.deposit;
}

/// عملية واحدة في سجل المحفظة.
@immutable
class WalletTransaction {
  const WalletTransaction({
    required this.id,
    required this.type,
    required this.amount,
    this.note = '',
    this.createdAt,
  });

  final String id;
  final TxType type;
  final double amount;
  final String note;
  final DateTime? createdAt;

  /// المبلغ بإشارته (موجب للإيداع، سالب للسحب).
  double get signedAmount => type.isCredit ? amount : -amount;

  Map<String, dynamic> toMap() => {
        'type': type.id,
        'amount': amount,
        'note': note,
        'createdAt': (createdAt ?? DateTime.now().toUtc()).toIso8601String(),
      };

  factory WalletTransaction.fromMap(String id, Map<String, dynamic> map) =>
      WalletTransaction(
        id: id,
        type: TxType.fromId(readAs<String>(map['type'])),
        amount: readNum(map['amount'])?.toDouble() ?? 0,
        note: readAs<String>(map['note']) ?? '',
        createdAt: DateTime.tryParse(readAs<String>(map['createdAt']) ?? ''),
      );
}
