import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/orders/domain/order.dart';
import 'package:maak/src/features/reports/application/reports_analytics.dart';
import 'package:maak/src/features/reports/domain/station_report.dart';

Order _order(DateTime createdAt, OrderStatus status, {double price = 10}) =>
    Order(
      id: '${createdAt.microsecondsSinceEpoch}',
      customerId: 'u1',
      stationId: 's1',
      stationName: 'محطة',
      items: [
        OrderItem(productId: 'g5', name: 'جالون', price: price, quantity: 1),
      ],
      deliveryFee: 0,
      status: status,
      addressLabel: 'المنزل',
      addressSummary: 'عمّان',
      createdAt: createdAt,
    );

void main() {
  // ٢٢ أكتوبر الساعة ٩ صباحاً بالتوقيت المحلي.
  final now = DateTime(2026, 10, 22, 9);

  group('تقرير المحطة', () {
    test('المبيعات من المُسلَّم فقط، والعدد يستثني الملغى', () {
      final report = buildStationReport(
        period: ReportPeriod.day,
        now: now,
        orders: [
          _order(DateTime(2026, 10, 22, 8), OrderStatus.delivered),
          _order(DateTime(2026, 10, 22, 8), OrderStatus.onTheWay, price: 7),
          _order(DateTime(2026, 10, 22, 7), OrderStatus.cancelled, price: 50),
        ],
      );
      expect(report.totalSales, 10);
      expect(report.orderCount, 2);
      expect(report.avgOrder, 10);
      expect(report.status.total, 3);
    });

    test('"اليوم" يبدأ من منتصف الليل لا قبل ٢٤ ساعة', () {
      final report = buildStationReport(
        period: ReportPeriod.day,
        now: now,
        orders: [
          // مساء الأمس: داخل آخر ٢٤ ساعة لكنه ليس من اليوم.
          _order(DateTime(2026, 10, 21, 22), OrderStatus.delivered),
        ],
      );
      expect(report.totalSales, 0);
      expect(report.orderCount, 0);
    });

    test('لا نسبة تغيّر حين لا توجد فترة سابقة يُقاس عليها', () {
      final empty = buildStationReport(
        period: ReportPeriod.month,
        now: now,
        orders: [],
      );
      expect(empty.salesChangePct, isNull);
      expect(empty.orderChangePct, isNull);

      final firstSales = buildStationReport(
        period: ReportPeriod.month,
        now: now,
        orders: [_order(DateTime(2026, 10, 20), OrderStatus.delivered)],
      );
      expect(firstSales.salesChangePct, isNull);
    });

    test('المقارنة مع نفس المدّة المنقضية من الأمس', () {
      final report = buildStationReport(
        period: ReportPeriod.day,
        now: now,
        orders: [
          _order(DateTime(2026, 10, 22, 8), OrderStatus.delivered, price: 15),
          _order(DateTime(2026, 10, 21, 8), OrderStatus.delivered),
          // بعد الساعة ٩ أمس: خارج المدّة المقابلة.
          _order(DateTime(2026, 10, 21, 20), OrderStatus.delivered),
        ],
      );
      expect(report.salesChangePct, closeTo(50, 0.001));
    });

    test('الأوقات المخزّنة UTC تُحسب بالتوقيت المحلي', () {
      final local = DateTime(2026, 10, 22, 6);
      final report = buildStationReport(
        period: ReportPeriod.day,
        now: now,
        orders: [_order(local.toUtc(), OrderStatus.delivered)],
      );
      // ٦ صباحاً تقع في نافذة ٤ص–٨ص.
      expect(report.peakHours[1].value, 1);
      expect(report.salesTrend[1].value, 10);
    });

    test('منحنى السنة ١٢ شهراً ينتهي بالشهر الحالي', () {
      final report = buildStationReport(
        period: ReportPeriod.year,
        now: now,
        orders: [
          _order(DateTime(2026, 10, 1), OrderStatus.delivered),
          _order(DateTime(2025, 11, 3), OrderStatus.delivered, price: 4),
        ],
      );
      expect(report.salesTrend, hasLength(12));
      expect(report.salesTrend.first.value, 4);
      expect(report.salesTrend.last.value, 10);
    });
  });
}
