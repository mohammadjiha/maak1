import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/orders/domain/order.dart';
import 'package:maak/src/features/reports/application/reports_analytics.dart';
import 'package:maak/src/features/reports/domain/station_report.dart';

/// لحظة بتوقيت عمّان (UTC+3) كقيمة UTC، فلا تعتمد الاختبارات على منطقة
/// الجهاز الذي تعمل عليه.
DateTime amman(int y, int m, int d, [int h = 0, int min = 0]) =>
    DateTime.utc(y, m, d, h, min).subtract(const Duration(hours: 3));

Order _order(
  DateTime createdAt,
  OrderStatus status, {
  double price = 10,
  int quantity = 1,
  String productId = 'g5',
  String name = 'جالون',
  double deliveryFee = 0,
  double floorFee = 0,
  String? cancelledBy,
  List<OrderStatusEvent> history = const [],
}) => Order(
  id: '${createdAt.microsecondsSinceEpoch}$productId$status',
  customerId: 'u1',
  stationId: 's1',
  stationName: 'محطة',
  items: [
    OrderItem(
      productId: productId,
      name: name,
      price: price,
      quantity: quantity,
    ),
  ],
  deliveryFee: deliveryFee,
  floorFee: floorFee,
  status: status,
  addressLabel: 'المنزل',
  addressSummary: 'عمّان',
  createdAt: createdAt,
  cancelledBy: cancelledBy,
  statusHistory: history,
);

void main() {
  // ٢٢ أكتوبر الساعة ٩ صباحاً بتوقيت عمّان.
  final now = amman(2026, 10, 22, 9);

  group('تقرير المحطة', () {
    test('المبيعات من المُسلَّم فقط، والعدد يستثني الملغى', () {
      final report = buildStationReport(
        period: ReportPeriod.day,
        now: now,
        orders: [
          _order(amman(2026, 10, 22, 8), OrderStatus.delivered),
          _order(amman(2026, 10, 22, 8), OrderStatus.onTheWay, price: 7),
          _order(amman(2026, 10, 22, 7), OrderStatus.cancelled, price: 50),
        ],
      );
      expect(report.totalSales, 10);
      expect(report.orderCount, 2);
      expect(report.avgOrder, 10);
      expect(report.status.total, 3);
    });

    test('متوسط الطلب = قيمة المُسلَّم ÷ عدد المُسلَّم (10 و20 ← 15)', () {
      final report = buildStationReport(
        period: ReportPeriod.day,
        now: now,
        orders: [
          _order(amman(2026, 10, 22, 8), OrderStatus.delivered),
          _order(amman(2026, 10, 22, 8, 30), OrderStatus.delivered, price: 20),
          // الجاري والملغى لا يدخلان البسط ولا المقام.
          _order(amman(2026, 10, 22, 8), OrderStatus.pending, price: 99),
          _order(amman(2026, 10, 22, 8), OrderStatus.cancelled, price: 99),
        ],
      );
      expect(report.totalSales, 30);
      expect(report.avgOrder, 15);
    });

    test('لا قسمة على صفر بلا طلبات', () {
      final report = buildStationReport(
        period: ReportPeriod.week,
        now: now,
        orders: [],
      );
      expect(report.avgOrder, 0);
      expect(report.totalSales, 0);
      expect(report.status.total, 0);
      expect(report.status.completedPct, 0);
    });

    test('تفصيل القيمة: منتجات وتوصيل وطابق', () {
      final report = buildStationReport(
        period: ReportPeriod.day,
        now: now,
        orders: [
          _order(
            amman(2026, 10, 22, 8),
            OrderStatus.delivered,
            price: 2,
            quantity: 3,
            deliveryFee: 0.5,
            floorFee: 0.25,
          ),
        ],
      );
      expect(report.productSales, 6);
      expect(report.deliveryFees, 0.75);
      expect(report.totalSales, 6.75);
    });

    test('"اليوم" يبدأ من منتصف ليل عمّان لا قبل ٢٤ ساعة', () {
      final report = buildStationReport(
        period: ReportPeriod.day,
        now: now,
        orders: [
          // مساء الأمس بتوقيت عمّان: داخل آخر ٢٤ ساعة لكنه ليس من اليوم.
          _order(amman(2026, 10, 21, 22), OrderStatus.delivered),
          // ٠٠:٣٠ بعد منتصف الليل في عمّان (٢١:٣٠ UTC من الأمس): من اليوم.
          _order(amman(2026, 10, 22, 0, 30), OrderStatus.delivered, price: 4),
        ],
      );
      expect(report.totalSales, 4);
      expect(report.orderCount, 1);
    });

    test('توقيت عمّان لا توقيت الجهاز: ساعة الذروة من UTC+3', () {
      // ٠٣:٠٠ UTC = ٠٦:٠٠ في عمّان ← نافذة ٤ص–٨ص (لا نافذة ١٢ص–٤ص).
      final report = buildStationReport(
        period: ReportPeriod.day,
        now: now,
        orders: [_order(DateTime.utc(2026, 10, 22, 3), OrderStatus.delivered)],
      );
      expect(report.peakHours[1].value, 1);
      expect(report.peakHours[0].value, 0);
      expect(report.salesTrend[1].value, 10);
    });

    test(
      'حدود نوافذ الذروة: ٤:٠٠ بالضبط في النافذة الثانية، ٣:٥٩ في الأولى',
      () {
        final report = buildStationReport(
          period: ReportPeriod.day,
          now: now,
          orders: [
            _order(amman(2026, 10, 22, 4), OrderStatus.pending),
            _order(amman(2026, 10, 22, 3, 59), OrderStatus.pending),
            // الملغى ليس نشاط طلب يُحسب.
            _order(amman(2026, 10, 22, 5), OrderStatus.cancelled),
          ],
        );
        expect(report.peakHours[0].value, 1);
        expect(report.peakHours[1].value, 1);
      },
    );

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
        orders: [_order(amman(2026, 10, 20), OrderStatus.delivered)],
      );
      expect(firstSales.salesChangePct, isNull);
    });

    test('المقارنة مع نفس المدّة المنقضية من الأمس', () {
      final report = buildStationReport(
        period: ReportPeriod.day,
        now: now,
        orders: [
          _order(amman(2026, 10, 22, 8), OrderStatus.delivered, price: 15),
          _order(amman(2026, 10, 21, 8), OrderStatus.delivered),
          // بعد الساعة ٩ أمس: خارج المدّة المقابلة.
          _order(amman(2026, 10, 21, 20), OrderStatus.delivered),
        ],
      );
      expect(report.salesChangePct, closeTo(50, 0.001));
    });

    test('منحنى السنة ١٢ شهراً ينتهي بالشهر الحالي', () {
      final report = buildStationReport(
        period: ReportPeriod.year,
        now: now,
        orders: [
          _order(amman(2026, 10, 1), OrderStatus.delivered),
          _order(amman(2025, 11, 3), OrderStatus.delivered, price: 4),
        ],
      );
      expect(report.salesTrend, hasLength(12));
      expect(report.salesTrend.first.value, 4);
      expect(report.salesTrend.last.value, 10);
    });

    test('الأكثر مبيعاً: المُسلَّم فقط، بمعرّف المنتج لا اسمه', () {
      final report = buildStationReport(
        period: ReportPeriod.day,
        now: now,
        orders: [
          // نفس الاسم لمنتجين مختلفين: يبقيان منفصلين.
          _order(
            amman(2026, 10, 22, 1),
            OrderStatus.delivered,
            productId: 'a',
            name: 'جالون',
            quantity: 2,
          ),
          _order(
            amman(2026, 10, 22, 2),
            OrderStatus.delivered,
            productId: 'b',
            name: 'جالون',
            quantity: 5,
          ),
          // تغيّر اسم المنتج a: يُجمع معه ويظهر باسمه الأحدث.
          _order(
            amman(2026, 10, 22, 3),
            OrderStatus.delivered,
            productId: 'a',
            name: 'جالون ١٩ لتر',
            quantity: 4,
          ),
          // الجاري والملغى لا يرفعان «الأكثر مبيعاً».
          _order(
            amman(2026, 10, 22, 4),
            OrderStatus.preparing,
            productId: 'c',
            name: 'كرتونة',
            quantity: 50,
          ),
          _order(
            amman(2026, 10, 22, 4),
            OrderStatus.cancelled,
            productId: 'c',
            name: 'كرتونة',
            quantity: 50,
          ),
        ],
      );
      expect(report.topProducts.map((p) => (p.label, p.value)).toList(), [
        ('جالون ١٩ لتر', 6),
        ('جالون', 5),
      ]);
    });

    test('حالات الطلبات: كل طلب في خانة واحدة، والرفض قبل القبول منفصل', () {
      final report = buildStationReport(
        period: ReportPeriod.day,
        now: now,
        orders: [
          _order(amman(2026, 10, 22, 1), OrderStatus.delivered),
          _order(amman(2026, 10, 22, 1), OrderStatus.arrived),
          // رفضته المحطة وهو قيد المراجعة.
          _order(
            amman(2026, 10, 22, 1),
            OrderStatus.cancelled,
            cancelledBy: 'station',
            history: const [OrderStatusEvent(status: OrderStatus.pending)],
          ),
          // ألغته المحطة بعد قبوله: إلغاء لا رفض.
          _order(
            amman(2026, 10, 22, 1),
            OrderStatus.cancelled,
            cancelledBy: 'station',
            history: const [
              OrderStatusEvent(status: OrderStatus.pending),
              OrderStatusEvent(status: OrderStatus.preparing),
            ],
          ),
          _order(
            amman(2026, 10, 22, 1),
            OrderStatus.cancelled,
            cancelledBy: 'customer',
          ),
        ],
      );
      expect(report.status.completed, 1);
      expect(report.status.inProgress, 1);
      expect(report.status.rejected, 1);
      expect(report.status.cancelled, 2);
      expect(report.status.total, 5);
      // عدد الطلبات يستثني الملغى والمرفوض.
      expect(report.orderCount, 2);
    });

    test('ساعة التقرير تتقدّم: طلب الأمس يخرج من "اليوم" بعد منتصف الليل', () {
      final orders = [_order(amman(2026, 10, 22, 23), OrderStatus.delivered)];
      final before = buildStationReport(
        period: ReportPeriod.day,
        now: amman(2026, 10, 22, 23, 59),
        orders: orders,
      );
      final after = buildStationReport(
        period: ReportPeriod.day,
        now: amman(2026, 10, 23, 0, 1),
        orders: orders,
      );
      expect(before.totalSales, 10);
      expect(after.totalSales, 0);
    });

    test('التقرير يُحفظ ويُستعاد كما هو (مع الحقول الجديدة)', () {
      final report = buildStationReport(
        period: ReportPeriod.day,
        now: now,
        orders: [
          _order(
            amman(2026, 10, 22, 8),
            OrderStatus.delivered,
            deliveryFee: 0.5,
          ),
        ],
      );
      final back = StationReport.fromMap(report.toMap());
      expect(back.totalSales, report.totalSales);
      expect(back.productSales, 10);
      expect(back.deliveryFees, 0.5);
      expect(back.status.rejected, report.status.rejected);
    });
  });

  group('نسب المبيعات لوقت التسليم', () {
    test('طلب أُنشئ أمس وسُلّم اليوم: مبيعاته اليوم، وعدده أمس', () {
      final created = amman(2026, 10, 21, 23);
      final o = _order(
        created,
        OrderStatus.delivered,
        price: 12,
        history: [
          OrderStatusEvent(status: OrderStatus.pending, at: created),
          OrderStatusEvent(
            status: OrderStatus.delivered,
            at: amman(2026, 10, 22, 1),
          ),
        ],
      );
      final today = buildStationReport(
        period: ReportPeriod.day,
        now: now,
        orders: [o],
      );
      expect(today.totalSales, 12);
      expect(today.avgOrder, 12);
      expect(today.topProducts.single.value, 1);
      expect(today.orderCount, 0);
      expect(today.status.total, 0);
      expect(today.salesTrend.first.value, 12);
    });

    test('طلب مُسلَّم بلا سجل حالة يُنسب لوقت إنشائه', () {
      final report = buildStationReport(
        period: ReportPeriod.day,
        now: now,
        orders: [_order(amman(2026, 10, 22, 8), OrderStatus.delivered)],
      );
      expect(report.totalSales, 10);
    });

    test('المقارنة بالأمس تستعمل وقت التسليم أيضاً', () {
      final report = buildStationReport(
        period: ReportPeriod.day,
        now: now,
        orders: [
          _order(
            amman(2026, 10, 20, 22),
            OrderStatus.delivered,
            history: [
              OrderStatusEvent(
                status: OrderStatus.delivered,
                at: amman(2026, 10, 21, 7),
              ),
            ],
          ),
          _order(amman(2026, 10, 22, 8), OrderStatus.delivered, price: 20),
        ],
      );
      expect(report.totalSales, 20);
      expect(report.salesChangePct, 100);
    });
  });
}
