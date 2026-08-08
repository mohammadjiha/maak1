import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../orders/domain/order.dart';
import '../../stations/domain/station.dart';
import '../data/admin_repository.dart';

final adminRepositoryProvider = Provider<AdminRepository?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return null;
  return AdminRepository(FirebaseFirestore.instance);
});

/// هل المستخدم الحالي مشرف؟
final isAdminProvider = FutureProvider<bool>((ref) async {
  final repo = ref.watch(adminRepositoryProvider);
  final uid = ref.watch(authStateProvider).value;
  if (repo == null || uid == null) return false;
  return repo.isAdmin(uid);
});

/// كل المحطات (للأدمن).
final adminStationsProvider = StreamProvider<List<Station>>((ref) {
  final repo = ref.watch(adminRepositoryProvider);
  if (repo == null) return Stream.value(const []);
  return repo.watchStations();
});

/// أحدث الطلبات على مستوى المنصّة.
final adminRecentOrdersProvider = StreamProvider<List<Order>>((ref) {
  final repo = ref.watch(adminRepositoryProvider);
  if (repo == null) return Stream.value(const []);
  return repo.watchRecentOrders();
});

/// عدد المستخدمين.
final adminUsersCountProvider = FutureProvider<int>((ref) async {
  final repo = ref.watch(adminRepositoryProvider);
  if (repo == null) return 0;
  return repo.usersCount();
});

/// إحصاءات لوحة الأدمن المحسوبة من المحطات والطلبات لحظياً.
@immutable
class AdminStats {
  const AdminStats({
    this.totalStations = 0,
    this.activeStations = 0,
    this.pendingStations = 0,
    this.ordersToday = 0,
    this.tradingVolume = 0,
    this.commissions = 0,
    this.completed = 0,
    this.inProgress = 0,
    this.cancelled = 0,
  });

  final int totalStations;
  final int activeStations;
  final int pendingStations;
  final int ordersToday;
  final double tradingVolume;
  final double commissions;
  final int completed;
  final int inProgress;
  final int cancelled;

  int get totalOrders => completed + inProgress + cancelled;
  double _pct(int v) => totalOrders == 0 ? 0 : v / totalOrders;
  double get completedPct => _pct(completed);
  double get inProgressPct => _pct(inProgress);
  double get cancelledPct => _pct(cancelled);
}

/// نسبة عمولة المنصّة من مبيعات الطلبات المكتملة.
const _kCommissionRate = 0.10;

final adminStatsProvider = Provider<AdminStats>((ref) {
  final stations = ref.watch(adminStationsProvider).value ?? const <Station>[];
  final orders = ref.watch(adminRecentOrdersProvider).value ?? const <Order>[];

  final now = DateTime.now();
  final startOfDay = DateTime(now.year, now.month, now.day);

  var ordersToday = 0;
  var volume = 0.0;
  var completedRevenue = 0.0;
  var completed = 0, inProgress = 0, cancelled = 0;

  for (final o in orders) {
    final t = o.createdAt;
    if (t != null && !t.isBefore(startOfDay)) ordersToday++;

    switch (o.status) {
      case OrderStatus.delivered:
        completed++;
        volume += o.total;
        completedRevenue += o.total;
      case OrderStatus.cancelled:
        cancelled++;
      default:
        inProgress++;
        volume += o.total;
    }
  }

  return AdminStats(
    totalStations: stations.length,
    activeStations: stations.where((s) => s.isVerified).length,
    pendingStations: stations.where((s) => !s.isVerified).length,
    ordersToday: ordersToday,
    tradingVolume: volume,
    commissions: completedRevenue * _kCommissionRate,
    completed: completed,
    inProgress: inProgress,
    cancelled: cancelled,
  );
});

/// المحطات قيد الانتظار (لم تُعتمد بعد).
final pendingStationsProvider = Provider<List<Station>>((ref) {
  final stations = ref.watch(adminStationsProvider).value ?? const <Station>[];
  return stations.where((s) => !s.isVerified).toList();
});

/// أعلى المحطات أداءً (بالتقييم ثم عدد التقييمات).
final topStationsProvider = Provider<List<Station>>((ref) {
  final stations = <Station>[
    ...(ref.watch(adminStationsProvider).value ?? const <Station>[])
  ];
  stations.sort((a, b) {
    final r = b.rating.compareTo(a.rating);
    return r != 0 ? r : b.ratingCount.compareTo(a.ratingCount);
  });
  return stations.take(5).toList();
});

/// بيانات مالك محطة (اسم/بريد/هاتف).
final stationOwnerProvider =
    FutureProvider.family<Map<String, dynamic>?, String>((ref, ownerId) async {
  final repo = ref.watch(adminRepositoryProvider);
  if (repo == null) return null;
  return repo.getUser(ownerId);
});

/// طلبات محطة معيّنة من ضمن الطلبات الحديثة (لأداء المبيعات والسجل).
final adminStationOrdersProvider =
    Provider.family<List<Order>, String>((ref, stationId) {
  final orders = ref.watch(adminRecentOrdersProvider).value ?? const <Order>[];
  return orders.where((o) => o.stationId == stationId).toList();
});

/// إجراءات إدارة المحطة: توثيق، حظر، تفعيل المتجر.
final adminStationActionsProvider =
    AsyncNotifierProvider<AdminStationActionsController, void>(
  AdminStationActionsController.new,
);

class AdminStationActionsController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> _update(String stationId, Map<String, dynamic> data) async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      final repo = ref.read(adminRepositoryProvider);
      if (repo == null) throw Exception('غير متاح.');
      await repo.updateStation(stationId, data);
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> setVerified(String id, bool v) =>
      _update(id, {'isVerified': v});
  Future<bool> setBlocked(String id, bool v) =>
      _update(id, {'blocked': v, if (v) 'isOpen': false});
  Future<bool> setActive(String id, bool v) => _update(id, {'isOpen': v});
}

/// اعتماد المحطات (اختصار يُستخدم في اللوحة الرئيسية).
final approveStationProvider =
    AsyncNotifierProvider<ApproveStationController, void>(
  ApproveStationController.new,
);

class ApproveStationController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<bool> approve(String stationId) async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      final repo = ref.read(adminRepositoryProvider);
      if (repo == null) throw Exception('غير متاح.');
      await repo.approveStation(stationId);
    });
    state = result;
    return !result.hasError;
  }
}
