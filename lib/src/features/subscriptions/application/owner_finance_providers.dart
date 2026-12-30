import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../orders/domain/order.dart';
import '../../reports/application/reports_providers.dart';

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

/// نسبة عمولة محطة صاحب الحساب كما يحسبها المشرف: نسبة خاصة بالمحطة
/// (stations/{id}.commissionRate، كسر عشري) إن وُجدت، وإلا النسبة العامة من
/// إعدادات المنصّة (config/platform.commissionRate، نسبة مئوية)، وإلا ١٠٪.
final ownerCommissionRateProvider = StreamProvider<double>((ref) {
  if (!ref.watch(firebaseReadyProvider)) {
    return Stream.value(kDefaultCommissionRate);
  }
  final stationId = ref.watch(ownerStationIdProvider);
  final db = FirebaseFirestore.instance;
  final platform = db.collection('config').doc('platform').snapshots();
  final controller = StreamController<double>();
  double? stationRate;
  double platformRate = kDefaultCommissionRate;
  void emit() => controller.add(stationRate ?? platformRate);

  final subs = <StreamSubscription<Object?>>[
    platform.listen((d) {
      final pct = d.data()?['commissionRate'];
      platformRate =
          pct is num && pct > 0 ? pct.toDouble() / 100 : kDefaultCommissionRate;
      emit();
    }, onError: (_) => emit()),
    if (stationId != null)
      db.collection('stations').doc(stationId).snapshots().listen((d) {
        final raw = d.data()?['commissionRate'];
        stationRate = raw is num && raw > 0 ? raw.toDouble() : null;
        emit();
      }, onError: (_) => emit()),
  ];
  ref.onDispose(() {
    for (final sub in subs) {
      sub.cancel();
    }
    controller.close();
  });
  return controller.stream;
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
    required this.threshold,
    this.lastSettlementAt,
    this.complete = true,
  });

  /// false = طلبات المحطة أو التسويات لم تُحمَّل من الخادم بعد أو تعذّر
  /// تحميلها: الأرقام ناقصة، فلا يُعرض «لا مديونية» كأنه حقيقة.
  final bool complete;

  final double sales;
  final double rate;
  final double commission;
  final double collected;
  final double debt;
  final String rule;

  /// الحد المالي الذي يطلب عنده المشرف التسوية (config/commission.threshold).
  final double threshold;
  final DateTime? lastSettlementAt;

  bool get isSettled => debt <= 0.01 && commission > 0;

  /// نسبة المديونية من الحد (٠..١).
  double get progress =>
      threshold <= 0 ? 0 : (debt / threshold).clamp(0, 1).toDouble();

  /// موعد التسوية القادمة حسب القاعدة؛ null لقواعد الحد/الحجم (بلا تاريخ).
  DateTime? nextSettlement(DateTime now) => switch (rule) {
        'monthly' => DateTime(now.year, now.month + 1, 0),
        'cycle10' => lastSettlementAt == null
            ? null
            : DateTime(lastSettlementAt!.year, lastSettlementAt!.month,
                lastSettlementAt!.day + 10),
        _ => null,
      };
}

final ownerFinanceProvider = Provider<OwnerFinance>((ref) {
  final ordersAsync = ref.watch(stationOrdersProvider);
  final settlementsAsync = ref.watch(mySettlementsProvider);
  final complete = !ordersAsync.hasError &&
      !settlementsAsync.hasError &&
      ordersAsync.hasValue &&
      settlementsAsync.hasValue;
  final orders = ordersAsync.value ?? const <Order>[];
  final settlements = settlementsAsync.value ?? const [];
  final config = ref.watch(commissionConfigProvider).value ?? const {};

  final sales = orders
      .where((o) => o.status == OrderStatus.delivered)
      .fold<double>(0, (s, o) => s + o.total);
  final rate =
      ref.watch(ownerCommissionRateProvider).value ?? kDefaultCommissionRate;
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
    threshold: (config['threshold'] as num?)?.toDouble() ?? 500,
    lastSettlementAt: settlements.isEmpty ? null : settlements.first.collectedAt,
    complete: complete,
  );
});
