import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../orders/domain/order.dart';
import '../../reports/application/reports_providers.dart';
import '../../stations/application/station_owner_providers.dart';

/// نسبة العمولة الافتراضية للمنصّة (مطابقة للوحة الأدمن).
const kDefaultCommissionRate = 0.10;

/// قاعدة التسوية التي ضبطها المشرف (config/commission).
final commissionConfigProvider = StreamProvider<Map<String, dynamic>>((ref) {
  if (!ref.watch(firebaseReadyProvider)) {
    return Stream.value(const {'rule': 'monthly', 'threshold': 500});
  }
  return FirebaseFirestore.instance
      .collection('config')
      .doc('commission')
      .snapshots()
      .map((d) => d.exists
          ? {'rule': 'monthly', 'threshold': 500, ...?d.data()}
          : const {'rule': 'monthly', 'threshold': 500});
});

/// تسويات/تحصيلات محطة صاحب الحساب.
final mySettlementsProvider = StreamProvider<List<SettlementRow>>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return Stream.value(const []);
  final uid = ref.watch(authStateProvider).value;
  if (uid == null) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('settlements')
      .where('ownerId', isEqualTo: uid)
      .snapshots()
      .map((s) {
    final list = s.docs.map((d) => SettlementRow.fromMap(d.data())).toList();
    list.sort((a, b) =>
        (b.collectedAt ?? DateTime(0)).compareTo(a.collectedAt ?? DateTime(0)));
    return list;
  });
});

@immutable
class SettlementRow {
  const SettlementRow({required this.amount, required this.note, this.collectedAt});
  final double amount;
  final String note;
  final DateTime? collectedAt;

  factory SettlementRow.fromMap(Map<String, dynamic> m) {
    final t = m['collectedAt'];
    return SettlementRow(
      amount: (m['amount'] as num?)?.toDouble() ?? 0,
      note: m['note'] as String? ?? 'تسوية',
      collectedAt: t is Timestamp ? t.toDate() : null,
    );
  }
}

/// ملخّص العمولة والمديونية لصاحب المحطة (يطابق حساب لوحة الأدمن).
@immutable
class OwnerFinance {
  const OwnerFinance({
    required this.sales,
    required this.rate,
    required this.commission,
    required this.collected,
    required this.debt,
    required this.rule,
  });

  final double sales;
  final double rate;
  final double commission;
  final double collected;
  final double debt;
  final String rule;

  bool get isSettled => debt <= 0.01 && commission > 0;
}

final ownerFinanceProvider = Provider<OwnerFinance>((ref) {
  final orders = ref.watch(stationOrdersProvider).value ?? const <Order>[];
  final settlements = ref.watch(mySettlementsProvider).value ?? const [];
  final config = ref.watch(commissionConfigProvider).value ?? const {};

  final sales = orders
      .where((o) => o.status == OrderStatus.delivered)
      .fold<double>(0, (s, o) => s + o.total);
  const rate = kDefaultCommissionRate;
  final commission = sales * rate;
  final collected =
      settlements.fold<double>(0, (s, x) => s + x.amount);
  final debt = (commission - collected).clamp(0, double.infinity).toDouble();

  return OwnerFinance(
    sales: sales,
    rate: rate,
    commission: commission,
    collected: collected,
    debt: debt,
    rule: config['rule'] as String? ?? 'monthly',
  );
});
