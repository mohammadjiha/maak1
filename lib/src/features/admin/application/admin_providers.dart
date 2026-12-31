import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/time/station_clock.dart';
import '../../auth/application/auth_providers.dart';
import '../../orders/domain/order.dart';
import '../../stations/domain/station.dart';
import '../../subscriptions/domain/commission.dart';
import '../../support/domain/ticket.dart';
import '../data/admin_repository.dart';
import '../domain/admin_doc.dart';

final adminRepositoryProvider = Provider<AdminRepository?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return null;
  return AdminRepository(FirebaseFirestore.instance);
});

/// هل المستخدم الحالي مشرف؟ (يُعاد حسابه عند تغيّر الحساب).
final isAdminProvider = FutureProvider<bool>((ref) async {
  final repo = ref.watch(adminRepositoryProvider);
  final uid = ref.watch(authStateProvider).value;
  if (repo == null || uid == null) return false;
  try {
    return await repo.isAdmin(uid);
  } catch (_) {
    // تعذّر القراءة (شبكة/صلاحية) = ليس مشرفاً؛ يكمل كمستخدم عادي.
    return false;
  }
});

// كل مزوّدات المشرف autoDispose: تُغلق اشتراكاتها عند الخروج من اللوحة
// فلا تبقى تستمع بعد تسجيل الخروج.

Stream<T> _empty<T>(T v) => Stream.value(v);

final adminStationsProvider =
    StreamProvider.autoDispose<List<Station>>((ref) {
  final repo = ref.watch(adminRepositoryProvider);
  return repo == null ? _empty(const []) : repo.watchStations();
});

/// وثائق المحطات الخام (لحقول التوثيق الإضافية).
final adminStationDocsProvider =
    StreamProvider.autoDispose<Map<String, AdminDoc>>((ref) {
  final repo = ref.watch(adminRepositoryProvider);
  return repo == null ? _empty(const {}) : repo.watchStationDocs();
});

final adminRecentOrdersProvider =
    StreamProvider.autoDispose<List<Order>>((ref) {
  final repo = ref.watch(adminRepositoryProvider);
  return repo == null ? _empty(const []) : repo.watchRecentOrders();
});

/// كل الطلبات الموصَّلة (للعمولات والديون وإجمالي المبيعات المكتملة).
final adminDeliveredOrdersProvider =
    StreamProvider.autoDispose<List<Order>>((ref) {
  final repo = ref.watch(adminRepositoryProvider);
  return repo == null ? _empty(const []) : repo.watchDeliveredOrders();
});

/// عمولة كل محطة من كل طلباتها الموصَّلة (لقطة كل طلب وقت تسليمه)، بنفس
/// حساب تطبيق صاحب المحطة. المفتاح معرّف المحطة.
final adminStationCommissionsProvider = Provider.autoDispose<
    Map<String, ({double sales, double commission, int orders})>>((ref) {
  final delivered =
      ref.watch(adminDeliveredOrdersProvider).value ?? const <Order>[];
  final docs = ref.watch(adminStationDocsProvider).value ?? const {};
  final platformPct =
      ref.watch(adminPlatformConfigProvider).data['commissionRate'];
  final byStation = <String, List<Order>>{};
  for (final o in delivered) {
    (byStation[o.stationId] ??= []).add(o);
  }
  return {
    for (final e in byStation.entries)
      e.key: deliveredCommission(
        e.value,
        resolveCommissionRate(docs[e.key]?.data['commissionRate'], platformPct),
      ),
  };
});

final adminOrderProvider =
    StreamProvider.autoDispose.family<Order?, String>((ref, id) {
  final repo = ref.watch(adminRepositoryProvider);
  return repo == null ? _empty(null) : repo.watchOrder(id);
});

final adminCustomerOrdersProvider =
    StreamProvider.autoDispose.family<List<Order>, String>((ref, uid) {
  final repo = ref.watch(adminRepositoryProvider);
  return repo == null ? _empty(const []) : repo.watchCustomerOrders(uid);
});

final adminStationOrdersProvider =
    StreamProvider.autoDispose.family<List<Order>, String>((ref, id) {
  final repo = ref.watch(adminRepositoryProvider);
  return repo == null ? _empty(const []) : repo.watchStationOrders(id);
});

/// مجموعة عامة بالاسم (users, tickets, plans, subscriptions, ...).
final adminCollectionProvider =
    StreamProvider.autoDispose.family<List<AdminDoc>, String>((ref, path) {
  final repo = ref.watch(adminRepositoryProvider);
  return repo == null ? _empty(const []) : repo.watchCollection(path);
});

final adminReviewsProvider = StreamProvider.autoDispose<List<AdminDoc>>((ref) {
  final repo = ref.watch(adminRepositoryProvider);
  return repo == null ? _empty(const []) : repo.watchAllReviews();
});

final adminDocProvider =
    StreamProvider.autoDispose.family<AdminDoc?, String>((ref, path) {
  final repo = ref.watch(adminRepositoryProvider);
  return repo == null ? _empty(null) : repo.watchDoc(path);
});

final adminTicketMessagesProvider =
    StreamProvider.autoDispose.family<List<AdminDoc>, String>((ref, id) {
  final repo = ref.watch(adminRepositoryProvider);
  return repo == null ? _empty(const []) : repo.watchTicketMessages(id);
});

/// رسائل محادثة بمسار مجموعتها (orders/{id}/messages أو
/// stations/{s}/customerChats/{c}/messages).
final adminMessagesProvider =
    StreamProvider.autoDispose.family<List<AdminDoc>, String>((ref, path) {
  final repo = ref.watch(adminRepositoryProvider);
  return repo == null ? _empty(const []) : repo.watchMessages(path);
});

/// كل المحادثات العامة بين العملاء والمحطات، الأحدث أولاً.
final adminStationChatsProvider =
    StreamProvider.autoDispose<List<AdminDoc>>((ref) {
  final repo = ref.watch(adminRepositoryProvider);
  if (repo == null) return _empty(const []);
  return repo.watchAllStationChats().map((list) => list.toList()
    ..sort((a, b) => (b.date('lastAt') ?? DateTime(2000))
        .compareTo(a.date('lastAt') ?? DateTime(2000))));
});

final adminWalletTxProvider =
    StreamProvider.autoDispose.family<List<AdminDoc>, String>((ref, uid) {
  final repo = ref.watch(adminRepositoryProvider);
  return repo == null ? _empty(const []) : repo.watchWalletTransactions(uid);
});

/// مجموعة فرعية تُجلب مرة (عناوين مستخدم، منتجات محطة).
final adminSubCollectionProvider =
    FutureProvider.autoDispose.family<List<AdminDoc>, String>((ref, path) {
  final repo = ref.watch(adminRepositoryProvider);
  return repo == null ? Future.value(const []) : repo.fetchSub(path);
});

/// المستخدمون مفهرسون بالمعرّف (لعرض الأسماء في الطلبات والمحافظ).
final adminUsersByIdProvider =
    Provider.autoDispose<Map<String, AdminDoc>>((ref) {
  final users = ref.watch(adminCollectionProvider('users')).value ?? const [];
  return {for (final u in users) u.id: u};
});

/// إعدادات المنصّة (نسبة العمولة، الدعم، المدن...).
final adminPlatformConfigProvider = Provider.autoDispose<AdminDoc>((ref) {
  return ref.watch(adminDocProvider('config/platform')).value ??
      const AdminDoc('platform', {});
});

/// نسبة عمولة المنصّة الافتراضية (من الإعدادات، وإلا 10٪).
final adminCommissionRateProvider = Provider.autoDispose<double>((ref) {
  final pct = ref.watch(adminPlatformConfigProvider).number('commissionRate', 10);
  return (pct <= 0 ? 10 : pct) / 100;
});

/// إحصاءات لوحة القيادة محسوبة لحظياً من المحطات والطلبات.
@immutable
class AdminStats {
  const AdminStats({
    this.totalStations = 0,
    this.verifiedStations = 0,
    this.pendingStations = 0,
    this.blockedStations = 0,
    this.ordersToday = 0,
    this.revenueToday = 0,
    this.tradingVolume = 0,
    this.commissions = 0,
    this.completed = 0,
    this.inProgress = 0,
    this.cancelled = 0,
  });

  final int totalStations;
  final int verifiedStations;
  final int pendingStations;
  final int blockedStations;
  final int ordersToday;
  final double revenueToday;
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

/// أرقام الطلبات في لوحة القيادة.
///
/// [recent] آخر الطلبات (عيّنة محدودة)، و[delivered] كل الطلبات الموصَّلة.
/// حجم التداول والإيراد من [delivered] كاملة (العيّنة وحدها كانت تُنقصهما
/// كلما زادت الطلبات)، يُضاف لحجم التداول ما هو جارٍ. إيراد اليوم = ما سُلّم
/// اليوم، بتوقيت الأردن، كما في تقارير المحطة. توزيع الحالات من [recent].
({
  int ordersToday,
  double revenueToday,
  double volume,
  int completed,
  int inProgress,
  int cancelled,
}) adminOrderStats(List<Order> recent, List<Order> delivered, DateTime now) {
  final wall = stationWallTime(now);
  bool isToday(DateTime? t) {
    if (t == null) return false;
    final w = stationWallTime(t);
    return w.year == wall.year && w.month == wall.month && w.day == wall.day;
  }

  final today = <String>{};
  var revenueToday = 0.0, volume = 0.0;
  var completed = 0, inProgress = 0, cancelled = 0;
  for (final o in delivered) {
    if (o.isTest) continue; // التجريبية لا تدخل إحصاءات المنصّة.
    volume += o.total;
    if (isToday(o.finishedAt)) revenueToday += o.total;
    if (isToday(o.createdAt)) today.add(o.id);
  }
  for (final o in recent) {
    if (o.isTest) continue;
    if (isToday(o.createdAt)) today.add(o.id);
    switch (o.status) {
      case OrderStatus.delivered:
        completed++;
      case OrderStatus.cancelled:
        cancelled++;
      default:
        inProgress++;
        volume += o.total;
    }
  }
  return (
    ordersToday: today.length,
    revenueToday: revenueToday,
    volume: volume,
    completed: completed,
    inProgress: inProgress,
    cancelled: cancelled,
  );
}

final adminStatsProvider = Provider.autoDispose<AdminStats>((ref) {
  final stations = ref.watch(adminStationsProvider).value ?? const <Station>[];
  final orders = ref.watch(adminRecentOrdersProvider).value ?? const <Order>[];
  // العمولات من كل الطلبات الموصَّلة بنسبة كل محطة (لا من عيّنة الأحدث).
  final commissions = ref
      .watch(adminStationCommissionsProvider)
      .values
      .fold<double>(0, (s, c) => s + c.commission);

  final delivered =
      ref.watch(adminDeliveredOrdersProvider).value ?? const <Order>[];
  final o = adminOrderStats(orders, delivered, DateTime.now());

  return AdminStats(
    totalStations: stations.length,
    verifiedStations: stations.where((s) => s.isVerified && !s.blocked).length,
    pendingStations: stations.where((s) => !s.isVerified && !s.blocked).length,
    blockedStations: stations.where((s) => s.blocked).length,
    ordersToday: o.ordersToday,
    revenueToday: o.revenueToday,
    tradingVolume: o.volume,
    commissions: commissions,
    completed: o.completed,
    inProgress: o.inProgress,
    cancelled: o.cancelled,
  );
});

/// عدّادات «يحتاج انتباهك» — تظهر كشارات في القائمة ولوحة القيادة.
@immutable
class AdminAttention {
  const AdminAttention({
    this.pendingKyc = 0,
    this.walletRequests = 0,
    this.openTickets = 0,
    this.openReports = 0,
  });

  final int pendingKyc;
  final int walletRequests;
  final int openTickets;
  final int openReports;

  int get total => pendingKyc + walletRequests + openTickets + openReports;
}

final adminAttentionProvider = Provider.autoDispose<AdminAttention>((ref) {
  final stations = ref.watch(adminStationsProvider).value ?? const <Station>[];
  final reqs =
      ref.watch(adminCollectionProvider('walletRequests')).value ?? const [];
  final tickets = ref.watch(adminCollectionProvider('tickets')).value ?? const [];
  final reports = ref.watch(adminCollectionProvider('reports')).value ?? const [];
  return AdminAttention(
    pendingKyc: stations.where((s) => !s.isVerified && !s.blocked).length,
    walletRequests: reqs.where((r) => r.str('status') == 'pending').length,
    // تذاكر فيها رسالة جديدة من صاحبها بانتظار ردّ الدعم.
    openTickets: tickets.where((d) {
      final t = Ticket.fromMap(d.id, d.data);
      return t.supportUnread && t.status != TicketStatus.resolved;
    }).length,
    openReports: reports
        .where((r) => (r.str('status').isEmpty ? 'open' : r.str('status')) ==
            'open')
        .length,
  );
});
