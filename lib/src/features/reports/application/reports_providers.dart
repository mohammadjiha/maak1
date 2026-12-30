import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../account_type/domain/account_type.dart';
import '../../auth/application/auth_providers.dart';
import '../../onboarding/application/onboarding_providers.dart';
import '../../orders/application/order_providers.dart';
import '../../orders/domain/order.dart';
import '../../profile/application/profile_providers.dart';
import '../../stations/application/station_providers.dart';
import '../data/reports_local_cache.dart';
import '../domain/station_report.dart';
import 'reports_analytics.dart';

/// الفترة المختارة في أعلى شاشة التقارير.
final selectedPeriodProvider =
    NotifierProvider<SelectedPeriodNotifier, ReportPeriod>(
      SelectedPeriodNotifier.new,
    );

class SelectedPeriodNotifier extends Notifier<ReportPeriod> {
  @override
  ReportPeriod build() => ReportPeriod.month;

  void select(ReportPeriod period) => state = period;
}

final reportsLocalCacheProvider = Provider<ReportsLocalCache>((ref) {
  return ReportsLocalCache(ref.watch(sharedPreferencesProvider));
});

/// معرّف محطة صاحب الحساب الحالي، مع تراجع لمحطة العرض في وضع التطوير.
final ownerStationIdProvider = Provider<String?>((ref) {
  final profile = ref.watch(currentProfileProvider).value;
  if (!ref.watch(firebaseReadyProvider)) {
    final fromProfile = profile?.stationId;
    return fromProfile != null && fromProfile.isNotEmpty
        ? fromProfile
        : 'naqaa';
  }
  // نوع الحساب المخزّن هو الحكم: العميل لا لوحة محطة له ولو حمل ملفه stationId.
  if (profile?.accountType != AccountType.stationOwner) return null;
  // القواعد تسمح بربط الملف بمحطة صاحبه فقط. إن ضاع الربط (حُذف ملفه ثم
  // أكمله، أو فشلت كتابته بعد إنشاء المحطة) فمعرّف محطته هو uid.
  final linked = profile!.stationId;
  return linked != null && linked.isNotEmpty ? linked : profile.uid;
});

/// طلبات محطة صاحب الحساب، متابَعة لحظياً.
final stationOrdersProvider = StreamProvider<List<Order>>((ref) {
  final stationId = ref.watch(ownerStationIdProvider);
  if (stationId == null) return Stream.value(const []);
  // الطلبات التجريبية (يحاكي التطبيق مندوبها بنفسه) لا تخصّ المحطة: لا تظهر
  // في قائمتها ولا تدخل جولات توصيلها ولا تقاريرها.
  return ref
      .watch(orderRepositoryProvider)
      .watchForStation(stationId)
      .map(
        (orders) => [
          for (final o in orders)
            if (!o.isTest) o,
        ],
      );
});

/// تقييم المحطة وعدد تقييماتها من وثيقتها (لبطاقة "متوسط التقييم"). يحسبهما
/// الخادم من مراجعات العملاء.
final ownerStationRatingProvider = Provider<({double rating, int count})>((
  ref,
) {
  final stationId = ref.watch(ownerStationIdProvider);
  final station = stationId == null
      ? null
      : ref.watch(stationProvider(stationId)).value;
  return (rating: station?.rating ?? 0, count: station?.ratingCount ?? 0);
});

/// زيارات المتجر: تحتاج مصدر أحداث منفصل. نعرض قيمة تجريبية في وضع التطوير،
/// و null في وضع Firebase حتى يُضاف مصدر حقيقي (فيظهر "—").
final storeVisitsProvider = Provider<int?>((ref) {
  if (ref.watch(firebaseReadyProvider)) return null;
  return switch (ref.watch(selectedPeriodProvider)) {
    ReportPeriod.day => 62,
    ReportPeriod.week => 430,
    ReportPeriod.month => 1840,
    ReportPeriod.year => 22000,
  };
});

/// ساعة التقرير: تتقدّم كل دقيقة، فيُعاد الحساب عند منتصف الليل وحدود
/// الفترات ولو لم يتغيّر أي طلب (كان «اليوم» يبقى أمس حتى يصل طلب جديد).
final reportClockProvider = NotifierProvider<ReportClock, DateTime>(
  ReportClock.new,
);

class ReportClock extends Notifier<DateTime> {
  @override
  DateTime build() {
    final timer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => state = DateTime.now(),
    );
    ref.onDispose(timer.cancel);
    return DateTime.now();
  }
}

/// ما تعرضه لوحة المحطة: التقرير، ومصدره.
///
/// [cachedAt] غير null = أرقام محفوظة على الجهاز من ذلك الوقت، لا من الخادم
/// الآن (أثناء التحميل أو بعد خطأ). [error] = سبب تعذّر التحديث إن وُجد.
/// صفر مبيعات مع [cachedAt] null و[error] null = صفر حقيقي من الخادم.
@immutable
class ReportView {
  const ReportView({required this.report, this.cachedAt, this.error});

  final StationReport report;
  final DateTime? cachedAt;
  final Object? error;

  bool get isStale => cachedAt != null;
}

/// التقرير الحالي:
/// - يُحسب لحظياً من طلبات المحطة كلما تغيّرت (ومع تقدّم الساعة).
/// - أثناء التحميل أو عند الخطأ يُعرض آخر محفوظ على الجهاز موسوماً بوقته
///   وبالخطأ، لا كبيانات حالية. بلا محفوظ: تحميل أو خطأ صريح (خطأ صلاحية لا
///   يظهر كلوحة بأصفار).
/// - يُحفظ على الجهاز مع كل حساب جديد، لكل حساب ومحطة وفترة.
final stationReportProvider = Provider<AsyncValue<ReportView>>((ref) {
  final period = ref.watch(selectedPeriodProvider);
  final rating = ref.watch(ownerStationRatingProvider);
  final visits = ref.watch(storeVisitsProvider);
  final now = ref.watch(reportClockProvider);
  final uid = ref.watch(authStateProvider).value;
  final stationId = ref.watch(ownerStationIdProvider);
  final cache = ref.watch(reportsLocalCacheProvider);
  final ordersAsync = ref.watch(stationOrdersProvider);

  CachedReport? cached() => uid == null || stationId == null
      ? null
      : cache.read(uid, stationId, period);

  // الخطأ أولاً: بعد خطأ يحتفظ AsyncValue بآخر بيانات، ولا نريد عرضها
  // كأنها مؤكدة.
  if (ordersAsync.hasError) {
    final c = cached();
    return c != null
        ? AsyncData(
            ReportView(
              report: c.report,
              cachedAt: c.computedAt,
              error: ordersAsync.error,
            ),
          )
        : AsyncError(ordersAsync.error!, ordersAsync.stackTrace!);
  }
  final orders = ordersAsync.value;
  if (orders == null) {
    final c = cached();
    return c != null
        ? AsyncData(ReportView(report: c.report, cachedAt: c.computedAt))
        : const AsyncLoading();
  }
  final report = buildStationReport(
    orders: orders,
    period: period,
    rating: rating.rating,
    ratingCount: rating.count,
    visits: visits,
    now: now,
  );
  if (uid != null && stationId != null) {
    // حفظ على الجهاز (fire-and-forget).
    cache.write(uid, stationId, period, report);
  }
  return AsyncData(ReportView(report: report));
});
