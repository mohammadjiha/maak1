import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../onboarding/application/onboarding_providers.dart';
import '../../orders/application/order_providers.dart';
import '../../orders/domain/order.dart';
import '../../profile/application/profile_providers.dart';
import '../../reports/application/reports_providers.dart';
import '../data/driver_repository.dart';
import '../domain/station_driver.dart';

final driverRepositoryProvider = Provider<DriverRepository>((ref) {
  if (ref.watch(firebaseReadyProvider)) {
    return FirestoreDriverRepository(FirebaseFirestore.instance);
  }
  return DevDriverRepository();
});

/// المحطة التي يعمل الحساب الحالي مندوباً لها (null = ليس مندوباً).
final myDriverStationIdProvider = Provider<String?>((ref) {
  final profile = ref.watch(currentProfileProvider).value;
  if (profile == null) return null;
  if (profile.isDriver) return profile.driverStationId;
  // وضع التطوير: الملف لا يُحدَّث من مستودع المندوبين.
  final repo = ref.watch(driverRepositoryProvider);
  if (repo is DevDriverRepository) return repo.links[profile.uid];
  return null;
});

/// المندوب حساب عميل عادي بقدرة توصيل إضافية: نفس الهوية ونفس العناوين
/// والسلال والطلبات. هذا يحدّد الواجهة المعروضة له الآن: وضع التوصيل
/// (الافتراضي) أو وضع العميل. يُحفظ على الجهاز لكل حساب، ولا يمنح أي صلاحية
/// (الصلاحيات في القواعد بحسب وثيقة المندوب وحدها).
final driverCustomerModeProvider =
    NotifierProvider<DriverCustomerModeNotifier, bool>(
      DriverCustomerModeNotifier.new,
    );

class DriverCustomerModeNotifier extends Notifier<bool> {
  String? get _key {
    final uid = ref.read(authStateProvider).value;
    return uid == null ? null : 'driver_customer_mode_$uid';
  }

  @override
  bool build() {
    final uid = ref.watch(authStateProvider).value;
    if (uid == null) return false;
    return ref
            .watch(sharedPreferencesProvider)
            .getBool('driver_customer_mode_$uid') ??
        false;
  }

  /// true = واجهة العميل، false = واجهة التوصيل.
  Future<void> set(bool customerMode) async {
    state = customerMode;
    final key = _key;
    if (key != null) {
      await ref.read(sharedPreferencesProvider).setBool(key, customerMode);
    }
  }
}

/// وثيقة المندوب في محطته (حالة التفعيل)، لحسابه هو.
final myDriverRecordProvider = StreamProvider<StationDriver?>((ref) {
  final stationId = ref.watch(myDriverStationIdProvider);
  final uid = ref.watch(authStateProvider).value;
  if (stationId == null || uid == null) return Stream.value(null);
  return ref.watch(driverRepositoryProvider).watchDriver(stationId, uid);
});

/// الطلبات المسندة للمندوب الحالي (كلها، الجارية والمنتهية).
final myDriverOrdersProvider = StreamProvider<List<Order>>((ref) {
  final stationId = ref.watch(myDriverStationIdProvider);
  final uid = ref.watch(authStateProvider).value;
  final active = ref.watch(myDriverRecordProvider).value?.active ?? false;
  if (stationId == null || uid == null || !active) {
    return Stream.value(const []);
  }
  return ref
      .watch(orderRepositoryProvider)
      .watchForDriver(stationId, uid)
      .map(
        (list) => [
          for (final o in list)
            if (!o.isTest) o,
        ],
      );
});

/// طلبات شاشات التوصيل (الجولة): للمندوب طلباته المسندة، ولصاحب المحطة
/// كل طلبات محطته — فتعمل نفس الشاشة للاثنين.
final deliveryOrdersProvider = Provider<AsyncValue<List<Order>>>((ref) {
  if (ref.watch(myDriverStationIdProvider) != null &&
      ref.watch(ownerStationIdProvider) == null) {
    return ref.watch(myDriverOrdersProvider);
  }
  return ref.watch(stationOrdersProvider);
});

/// مندوبو محطة صاحب الحساب.
final stationDriversProvider = StreamProvider<List<StationDriver>>((ref) {
  final stationId = ref.watch(ownerStationIdProvider);
  if (stationId == null) return Stream.value(const []);
  return ref.watch(driverRepositoryProvider).watchDrivers(stationId);
});

/// دعوات المحطة غير المستعملة.
final stationInvitesProvider = StreamProvider<List<DriverInvite>>((ref) {
  final stationId = ref.watch(ownerStationIdProvider);
  if (stationId == null) return Stream.value(const []);
  return ref.watch(driverRepositoryProvider).watchInvites(stationId);
});

/// إجراءات المندوبين والإسناد. كل إجراء يعيد true عند النجاح، والخطأ في
/// state ليعرضه المستدعي.
final driverActionsProvider =
    AsyncNotifierProvider<DriverActionsController, void>(
      DriverActionsController.new,
    );

class DriverActionsController extends AsyncNotifier<void> {
  @override
  void build() {}

  Future<T?> _run<T>(Future<T> Function() action) async {
    state = const AsyncValue.loading();
    T? value;
    final result = await AsyncValue.guard(() async {
      value = await action();
    });
    state = result;
    return result.hasError ? null : value;
  }

  DriverRepository get _repo => ref.read(driverRepositoryProvider);

  Future<String?> createInvite() => _run(() async {
    final stationId = ref.read(ownerStationIdProvider);
    final uid = ref.read(authStateProvider).value;
    if (stationId == null || uid == null) throw Exception('غير متاح.');
    return _repo.createInvite(stationId, uid);
  });

  Future<bool> deleteInvite(String code) async =>
      await _run(() async {
        await _repo.deleteInvite(code);
        return true;
      }) ??
      false;

  Future<bool> setActive(StationDriver d, bool active) async =>
      await _run(() async {
        final stationId = ref.read(ownerStationIdProvider);
        if (stationId == null) throw Exception('غير متاح.');
        await _repo.setActive(stationId, d.uid, active);
        return true;
      }) ??
      false;

  Future<bool> remove(StationDriver d) async =>
      await _run(() async {
        final stationId = ref.read(ownerStationIdProvider);
        if (stationId == null) throw Exception('غير متاح.');
        await _repo.remove(stationId, d.uid);
        return true;
      }) ??
      false;

  /// الحساب الحالي ينضم مندوباً بالرمز.
  Future<bool> join(String code) async =>
      await _run(() async {
        final profile = ref.read(currentProfileProvider).value;
        if (profile == null) throw Exception('أكمل ملفك أولاً.');
        if (normalizeInviteCode(code).length < 8) {
          throw const InviteException('الرمز 8 رموز، تأكد منه.');
        }
        await _repo.join(
          code: code,
          uid: profile.uid,
          name: profile.fullName,
          phone: profile.phone,
        );
        ref.invalidate(myDriverStationIdProvider);
        // انضم الآن: يبدأ بواجهة التوصيل (ويبدّل للعميل متى شاء).
        await ref.read(driverCustomerModeProvider.notifier).set(false);
        return true;
      }) ??
      false;

  /// المندوب يترك العمل مع المحطة.
  Future<bool> leave() async =>
      await _run(() async {
        final stationId = ref.read(myDriverStationIdProvider);
        final uid = ref.read(authStateProvider).value;
        if (stationId == null || uid == null) return true;
        await _repo.leave(stationId, uid);
        ref.invalidate(myDriverStationIdProvider);
        return true;
      }) ??
      false;

  /// صاحب المحطة يسند الطلب لمندوب (null = يلغي الإسناد).
  Future<bool> assign(Order order, StationDriver? driver) async =>
      await _run(() async {
        if (driver != null && !driver.active) {
          throw Exception('المندوب موقوف. فعّله أولاً.');
        }
        await ref
            .read(orderRepositoryProvider)
            .assign(
              order.id,
              driverId: driver?.uid ?? '',
              driverName: driver?.name ?? '',
              driverPhone: driver?.phone ?? '',
            );
        return true;
      }) ??
      false;

  /// إسناد عدة طلبات لمندوب واحد (مثلاً طلبات منطقة واحدة). يعيد عدد ما
  /// أُسند؛ الطلب الذي تغيّرت حالته يُتخطّى بدل إفشال الكل.
  Future<int> assignMany(Iterable<Order> orders, StationDriver driver) async {
    var done = 0;
    for (final o in orders) {
      if (await assign(o, driver)) done++;
    }
    return done;
  }

  /// المندوب/المحطة: تعذّر التوصيل.
  Future<bool> reportIssue(String orderId, String reason) async =>
      await _run(() async {
        await ref
            .read(orderRepositoryProvider)
            .reportDeliveryIssue(orderId, reason);
        return true;
      }) ??
      false;

  /// المندوب يؤكد تسليم الطلب بعد الوصول.
  Future<bool> confirmDelivered(String orderId,
          {bool cashReceived = false}) async =>
      await _run(() async {
        await ref
            .read(orderRepositoryProvider)
            .markDelivered(orderId, by: 'driver', cashReceived: cashReceived);
        return true;
      }) ??
      false;
}

/// المنطقة لتجميع الطلبات عند الإسناد: الحي/المنطقة من لقطة العنوان
/// («الشارع، المبنى — المنطقة، اللواء، المدينة»)، وإلا «بدون منطقة».
String orderArea(Order o) {
  final segments = o.addressSummary.split(' — ');
  final area = segments.length > 1 ? segments.last : '';
  final first = area
      .split('،')
      .map((p) => p.trim())
      .firstWhere((p) => p.isNotEmpty, orElse: () => '');
  return first.isEmpty ? 'بدون منطقة' : first;
}
